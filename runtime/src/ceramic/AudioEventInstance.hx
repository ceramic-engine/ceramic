package ceramic;

import ceramic.Shortcuts.*;

/**
 * One playing instance of an audio event: what `audio.play()` returns.
 *
 * ```haxe
 * var music = audio.play(Banks.MUSIC.MENU);
 * music.volume = 0.5;
 * music.onceComplete(this, () -> trace('over'));
 *
 * // Later: stops with the fade out set on the event
 * music.stop();
 * ```
 *
 * The volume, pitch and pan of an instance are its own: they apply on top
 * of those of its event, then of its bus and of the master bus.
 *
 * The instance is destroyed when its sound reaches its end or when it is
 * stopped. `complete` is emitted in the first case only.
 *
 * @see AudioEvent
 */
class AudioEventInstance extends Entity {

    /**
     * Emitted when the sound reached its end by itself. Not emitted when the
     * instance is stopped. The instance is destroyed right after.
     */
    @event function complete();

    /**
     * The event this instance plays.
     */
    public var event(default, null):AudioEvent;

    /**
     * The sound that was picked for this instance.
     */
    public var sound(default, null):Sound;

    /**
     * Volume of this instance, multiplied with the one of its event.
     */
    public var volume(default, set):Float = 1;
    function set_volume(volume:Float):Float {
        if (this.volume == volume) return volume;
        this.volume = volume;
        applyVolume();
        return volume;
    }

    /**
     * Pitch of this instance, multiplied with the one of its event.
     */
    public var pitch(default, set):Float = 1;
    function set_pitch(pitch:Float):Float {
        if (this.pitch == pitch) return pitch;
        this.pitch = pitch;
        applyPitch();
        return pitch;
    }

    /**
     * Pan of this instance, added to the one of its event.
     */
    public var pan(default, set):Float = 0;
    function set_pan(pan:Float):Float {
        if (this.pan == pan) return pan;
        this.pan = pan;
        applyPan();
        return pan;
    }

    /**
     * Whether this instance was paused with `pause()`.
     */
    public var paused(default, null):Bool = false;

    /**
     * `true` once `stop()` was called with a fade that is still running.
     */
    public var stopping(default, null):Bool = false;

    /**
     * `PLAYING` (also while it waits for the delay of its event), `PAUSED`
     * (by itself or because its bus is paused) or `STOPPED`.
     */
    public var state(get, never):SoundPlayerState;
    function get_state():SoundPlayerState {
        if (destroyed) return STOPPED;
        if (player != null) return player.state;
        return paused ? PAUSED : PLAYING;
    }

    /**
     * Playback position, in seconds from the start of the sound.
     */
    public var position(get, never):Float;
    function get_position():Float {
        return player != null ? player.position : 0;
    }

    /**
     * The player of the sound. `null` while the instance waits for the
     * delay of its event.
     */
    public var player(default, null):SoundPlayer = null;

    /** What the random variation of the event gave to this instance */
    var volumeFactor:Float;

    var pitchFactor:Float;

    var startOffset:Float;

    /** Gain of the fade in and of the fade out, from 0 to 1 */
    var fadeGain:Float = 1;

    var fadeTween:Tween = null;

    /** Time left before the sound starts, when the event has a delay */
    var delayLeft:Float = 0;

    @:allow(ceramic.AudioEvent)
    private function new(event:AudioEvent, sound:Sound, volumeFactor:Float, pitchFactor:Float, startOffset:Float) {

        super();

        this.event = event;
        this.sound = sound;
        this.volumeFactor = volumeFactor;
        this.pitchFactor = pitchFactor;
        this.startOffset = startOffset;

        if (sound == null) {
            // Nothing to play: the instance is over already
            destroy();
            return;
        }

        event._instances.push(this);
        @:privateAccess audio._instances.push(this);

        if (event.delay > 0) {
            delayLeft = event.delay;
            app.onUpdate(this, updateDelay);
        }
        else {
            start();
        }

    }

    function updateDelay(delta:Float):Void {

        if (paused) return;

        delayLeft -= delta;
        if (delayLeft <= 0) {
            app.offUpdate(updateDelay);
            start();
        }

    }

    function start():Void {

        var bus = audio.master;
        if (event.bus != null) {
            bus = audio.bus(event.bus);
            if (bus == null) bus = audio.createBus(event.bus);
        }

        if (event.fadeIn > 0) fadeGain = 0;

        var offset = startOffset;
        if (offset < 0) offset = 0;

        final newPlayer = sound.play(offset, event.loop, effectiveVolume(), effectivePan(), effectivePitch(), bus);

        if (newPlayer.destroyed) {
            // The backend plays nothing (audio is disabled or suspended)
            destroy();
            return;
        }

        player = newPlayer;
        newPlayer.onceComplete(this, playerComplete);
        newPlayer.onDestroy(this, playerDestroyed);

        if (paused) newPlayer.pause();

        if (event.fadeIn > 0) fadeTo(1, event.fadeIn, false);

    }

    /**
     * Pauses the instance. It can be resumed later from the same position.
     */
    public function pause():Void {

        if (paused) return;
        paused = true;
        if (player != null) player.pause();

    }

    /**
     * Resumes the instance from where it was paused.
     */
    public function resume():Void {

        if (!paused) return;
        paused = false;
        if (player != null) player.resume();

    }

    /**
     * Stops the instance. `complete` is not emitted.
     * @param fadeOut Duration of the fade, in seconds. The `fadeOut` of the
     *                event when not given. With `0` the sound is cut.
     */
    public function stop(?fadeOut:Float):Void {

        if (destroyed) return;

        final duration:Float = fadeOut != null ? fadeOut : event.fadeOut;

        if (duration <= 0 || player == null || paused) {
            destroy();
            return;
        }

        stopping = true;
        fadeTo(0, duration, true);

    }

    function fadeTo(gain:Float, duration:Float, stopAfter:Bool):Void {

        if (fadeTween != null) {
            final previous = fadeTween;
            fadeTween = null;
            previous.destroy();
        }

        final tween = Tween.start(this, Easing.LINEAR, duration, fadeGain, gain, function(value, time) {
            fadeGain = value;
            applyVolume();
        });
        fadeTween = tween;
        tween.onceComplete(this, function() {
            if (fadeTween == tween) fadeTween = null;
            if (stopAfter) destroy();
        });

    }

    /**
     * The volume given to the player: event, random variation, instance
     * and fade.
     */
    @:allow(ceramic.AudioEvent)
    inline function effectiveVolume():Float {

        return event.volume * volumeFactor * volume * fadeGain;

    }

    inline function effectivePitch():Float {

        return event.pitch * pitchFactor * pitch;

    }

    inline function effectivePan():Float {

        final result = event.pan + pan;
        return result < -1 ? -1 : (result > 1 ? 1 : result);

    }

    function applyVolume():Void {

        if (player != null) {
            // Not the setter of the player: it is the instance that fades
            @:bypassAccessor player.volume = effectiveVolume();
            @:privateAccess player.applyVolume();
        }

    }

    function applyPitch():Void {

        if (player != null) player.pitch = effectivePitch();

    }

    function applyPan():Void {

        if (player != null) player.pan = effectivePan();

    }

    /**
     * The settings of the event changed while this instance plays
     */
    function applyAll():Void {

        applyVolume();
        applyPitch();
        applyPan();
        if (player != null) player.loop = event.loop;

    }

    function playerComplete():Void {

        if (destroyed) return;
        player = null;
        emitComplete();
        destroy();

    }

    function playerDestroyed(_):Void {

        // Stopped from somewhere else: its sound or its bus was destroyed
        if (destroyed) return;
        player = null;
        destroy();

    }

    override function destroy() {

        if (fadeTween != null) {
            final tween = fadeTween;
            fadeTween = null;
            tween.destroy();
        }

        if (player != null) {
            final toStop = player;
            player = null;
            toStop.offDestroy(playerDestroyed);
            toStop.stop();
        }

        if (event != null) event._instances.remove(this);
        @:privateAccess audio._instances.remove(this);

        super.destroy();

    }

}
