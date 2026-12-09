package ceramic;

import ceramic.Shortcuts.*;

/**
 * Controls an individual sound playback instance.
 *
 * A SoundPlayer is what `sound.play()` returns: one playing instance of a
 * `Sound`. It lets you change its volume, pan, pitch, position and looping
 * while it plays, pause and resume it, fade it, and know when it is done.
 *
 * The player is destroyed when the sound reaches its end or when it is
 * stopped. `complete` is emitted in the first case only.
 *
 * ```haxe
 * var player = sound.play();
 * player.volume = 0.8;
 * player.pan = -0.5;
 *
 * // Do something when the sound is over
 * player.onceComplete(this, () -> trace('done'));
 *
 * // Pause and resume
 * player.pause();
 * Timer.delay(this, 2.0, () -> player.resume());
 *
 * // Fade out over 1 second, then stop
 * player.fadeOut(1.0);
 * ```
 *
 * The volume, pan and pitch of a player are its own: what is heard also
 * depends on those of its bus and of the master bus (see `AudioBus`).
 *
 * @see Sound
 * @see AudioBus
 */
class SoundPlayer extends Entity {

    /**
     * Emitted when the sound reached its end by itself. Not emitted when it
     * is stopped, nor each time a looping sound starts over. The player is
     * destroyed right after.
     */
    @event function complete();

    /**
     * The sound this player plays.
     */
    public var sound(default, null):Sound;

    /**
     * The bus this sound plays on.
     */
    public var bus(default, null):AudioBus;

    /**
     * Volume of this player (0.0 is silence, 1.0 full volume).
     * The volume of its bus and of the master bus apply on top of it.
     */
    public var volume(default, set):Float;
    function set_volume(volume:Float):Float {
        cancelFade();
        if (this.volume == volume) return volume;
        this.volume = volume;
        applyVolume();
        return volume;
    }

    /**
     * Pan of this player: -1.0 is left, 0.0 center, 1.0 right.
     * The pan of its bus and of the master bus are added to it.
     * Has no effect on a streamed sound.
     */
    public var pan(default, set):Float;
    function set_pan(pan:Float):Float {
        if (this.pan == pan) return pan;
        this.pan = pan;
        applyPan();
        return pan;
    }

    /**
     * Pitch of this player: 1.0 is the normal speed, 2.0 twice as fast and
     * an octave higher, 0.5 half as fast and an octave lower.
     * The pitch of its bus and of the master bus are multiplied with it.
     * Has no effect on a streamed sound.
     */
    public var pitch(default, set):Float;
    function set_pitch(pitch:Float):Float {
        if (this.pitch == pitch) return pitch;
        this.pitch = pitch;
        applyPitch();
        return pitch;
    }

    /**
     * Whether the sound starts over when it reaches its end.
     * Can be changed while the sound plays.
     */
    public var loop(default, set):Bool;
    function set_loop(loop:Bool):Bool {
        if (this.loop == loop) return loop;
        this.loop = loop;
        if (handle != null) {
            app.backend.audio.setLoop(handle, loop);
        }
        return loop;
    }

    /**
     * Playback position, in seconds from the start of the sound.
     * Setting it has no effect on a streamed sound.
     */
    public var position(get, set):Float;
    function get_position():Float {
        if (handle == null) return 0;
        return app.backend.audio.getPosition(handle);
    }
    function set_position(position:Float):Float {
        if (handle != null) {
            app.backend.audio.setPosition(handle, position);
        }
        return position;
    }

    /**
     * Start of the part of the sound it loops on, in seconds (see
     * `setLoopRegion()`).
     */
    public var loopStart(default, null):Float = 0;

    /**
     * End of the part of the sound it loops on, in seconds. `0` is the end
     * of the sound.
     */
    public var loopEnd(default, null):Float = 0;

    /**
     * Where the sound ends, in seconds from its start, instead of its own
     * end. `0` (the default) is the end of the sound. A sound that loops on
     * a part that ends before that position keeps looping. Has no effect on
     * a streamed sound.
     */
    public var endPosition(default, set):Float = 0;
    function set_endPosition(endPosition:Float):Float {
        if (endPosition < 0) endPosition = 0;
        if (this.endPosition == endPosition) return endPosition;
        this.endPosition = endPosition;
        if (handle != null) {
            app.backend.audio.setEndPosition(handle, endPosition);
        }
        return endPosition;
    }

    /**
     * Whether this player was paused with `pause()`. A player can also be
     * silent because its bus is paused: see `state`.
     */
    public var paused(default, null):Bool = false;

    /**
     * `PLAYING`, `PAUSED` (by itself or because its bus or the master bus
     * is paused) or `STOPPED` (the sound is over or was stopped).
     */
    public var state(get, never):SoundPlayerState;
    function get_state():SoundPlayerState {
        if (destroyed || handle == null) return STOPPED;
        return shouldBePaused() ? PAUSED : PLAYING;
    }

    /**
     * The handle of the backend. `null` when nothing plays: the player is
     * destroyed, or the backend could not play the sound.
     */
    var handle:backend.AudioHandle = null;

    /**
     * Whether the backend was asked to pause the sound
     */
    var backendPaused:Bool = false;

    var volumeTween:Tween = null;

    @:allow(ceramic.Sound)
    private function new(sound:Sound, bus:AudioBus, volume:Float, pan:Float, pitch:Float, position:Float, loop:Bool, time:Float = -1) {

        super();

        this.sound = sound;
        this.bus = bus;
        @:bypassAccessor this.volume = volume;
        @:bypassAccessor this.pan = pan;
        @:bypassAccessor this.pitch = pitch;
        @:bypassAccessor this.loop = loop;

        if (audio.ready) {
            if (time >= 0) {
                handle = app.backend.audio.playAt(sound.backendItem, volume, effectivePan(), effectivePitch(), position, loop, bus.index, time);
            }
            else {
                handle = app.backend.audio.play(sound.backendItem, volume, effectivePan(), effectivePitch(), position, loop, bus.index);
            }
        }

        if (handle == null) {
            // Nothing plays (audio is disabled or suspended): the player is over already
            destroy();
            return;
        }

        bus._players.push(this);
        audio._players.push(this);

        applyPaused();

    }

    /**
     * Pauses the sound. It can be resumed later from the same position.
     */
    public function pause():Void {

        if (paused) return;
        paused = true;
        applyPaused();

    }

    /**
     * Resumes the sound from where it was paused. If its bus or the master
     * bus is paused, the sound is heard again when that bus resumes.
     */
    public function resume():Void {

        if (!paused) return;
        paused = false;
        applyPaused();

    }

    /**
     * Sets the part of the sound it loops on. When the sound loops and
     * reaches `end`, it goes on from `start` without a gap: this is how a
     * music plays its intro once, then loops on what follows.
     *
     * ```haxe
     * var music = theme.play(0, true);
     * music.setLoopRegion(9.6, 86.4);
     *
     * // Later: leave the loop, the sound plays on to its end
     * music.loop = false;
     * ```
     *
     * Has no effect on a streamed sound.
     *
     * @param start Start of the loop, in seconds from the start of the sound
     * @param end End of the loop, in seconds. `0` is the end of the sound
     */
    public function setLoopRegion(start:Float, end:Float = 0):Void {

        if (start < 0) start = 0;
        if (end < 0) end = 0;

        loopStart = start;
        loopEnd = end;

        if (handle != null) {
            app.backend.audio.setLoopRegion(handle, start, end);
        }

    }

    /**
     * Stops the sound. The player is destroyed and cannot be used anymore.
     * `complete` is not emitted.
     */
    public function stop():Void {

        destroy();

    }

    /**
     * Brings the volume of this player to the given value over a duration.
     * Another fade, or setting `volume`, replaces a fade that is running.
     * @param volume The volume to reach
     * @param duration The duration of the fade, in seconds
     */
    public function fadeTo(volume:Float, duration:Float):Void {

        startFade(volume, duration, false);

    }

    /**
     * Brings the volume of this player to zero over a duration, then stops it.
     * @param duration The duration of the fade, in seconds
     */
    public function fadeOut(duration:Float):Void {

        startFade(0, duration, true);

    }

    function startFade(volume:Float, duration:Float, stopAfter:Bool):Void {

        cancelFade();

        if (destroyed) return;

        if (duration <= 0 || this.volume == volume) {
            this.volume = volume;
            if (stopAfter) stop();
            return;
        }

        final tween = Tween.start(this, Easing.LINEAR, duration, this.volume, volume, function(value, time) {
            @:bypassAccessor this.volume = value;
            applyVolume();
        });
        volumeTween = tween;
        tween.onceComplete(this, function() {
            if (volumeTween == tween) volumeTween = null;
            if (stopAfter) stop();
        });

    }

    function cancelFade():Void {

        if (volumeTween != null) {
            final tween = volumeTween;
            volumeTween = null;
            tween.destroy();
        }

    }

    inline function effectivePan():Float {

        var result = pan + bus.totalPan();
        if (!bus.isMaster) result += audio.master.totalPan();
        return result < -1 ? -1 : (result > 1 ? 1 : result);

    }

    inline function effectivePitch():Float {

        var result = pitch * bus.totalPitch();
        if (!bus.isMaster) result *= audio.master.totalPitch();
        return result;

    }

    inline function shouldBePaused():Bool {

        return paused || bus.paused || audio.master.paused;

    }

    function applyVolume():Void {

        if (handle == null) return;
        app.backend.audio.setVolume(handle, volume);

    }

    @:allow(ceramic.AudioBus)
    function applyPan():Void {

        if (handle == null) return;
        app.backend.audio.setPan(handle, effectivePan());

    }

    @:allow(ceramic.AudioBus)
    function applyPitch():Void {

        if (handle == null) return;
        app.backend.audio.setPitch(handle, effectivePitch());

    }

    @:allow(ceramic.AudioBus)
    function applyPaused():Void {

        if (handle == null) return;

        final shouldPause = shouldBePaused();
        if (shouldPause == backendPaused) return;

        backendPaused = shouldPause;
        if (shouldPause) {
            app.backend.audio.pause(handle);
        }
        else {
            app.backend.audio.resume(handle);
        }

    }

    /**
     * The backend tells that the sound reached its end.
     */
    function backendComplete():Void {

        if (destroyed) return;

        // The backend dropped the sound already: nothing to stop
        handle = null;

        emitComplete();
        destroy();

    }

    override function destroy() {

        cancelFade();

        if (handle != null) {
            final toStop = handle;
            handle = null;
            app.backend.audio.stop(toStop);
        }

        if (bus != null) {
            bus._players.remove(this);
        }
        audio._players.remove(this);

        super.destroy();

    }

}
