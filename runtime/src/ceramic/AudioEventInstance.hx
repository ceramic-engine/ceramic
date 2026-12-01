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

    /**
     * The visual this instance follows, if any (see `follow()`).
     */
    public var followed(default, null):Visual = null;

    /** The values of this instance for the parameters of its event */
    var localParams:Array<AudioParam> = null;

    /** What the curves of the event give now */
    var curveVolume:Float = 1;

    var curvePan:Float = 0;

    var curvePitch:Float = 1;

    /** What the position of the followed visual gives now */
    var positionVolume:Float = 1;

    var positionPan:Float = 0;

    static var _point:Point = new Point();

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

        // So that the sound starts where its parameters and its position put it
        computeDynamics();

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
     * Sets a parameter for this instance only. For a parameter of the
     * mixer, this instance stops following the value everything else
     * shares and keeps its own.
     *
     * ```haxe
     * var engine = audio.play(Banks.CAR.ENGINE);
     * engine.set('rpm', 0.6);
     * ```
     */
    public function set(name:String, value:Float):Void {

        if (destroyed) return;

        var param = localParam(name);
        if (param == null) {
            param = new AudioParam(name);
            var model:AudioParam = null;
            for (i in 0...event.params.length) {
                if (event.params[i].name == name) model = event.params[i];
            }
            if (model == null) model = audio.param(name);
            if (model != null) {
                param.min = model.min;
                param.max = model.max;
                param.speed = model.speed;
                param.defaultValue = model.defaultValue;
                param.jump(model.current);
            }
            if (localParams == null) localParams = [];
            localParams.push(param);
            // The first value given before the sound starts is where the parameter starts
            if (player == null) param.jump(value);
        }
        param.value = value;

    }

    /**
     * Gets the value of a parameter for this instance: its own if it has
     * one, the default of its event or the value of the mixer otherwise.
     */
    public function get(name:String):Float {

        final param = resolveParam(name);
        return param != null ? param.value : 0;

    }

    /**
     * Makes this instance follow a visual: its pan comes from how far to
     * the left or to the right of the listener the visual is on screen, and
     * its volume from its distance to the listener (see `audio.listener`
     * and the position settings of the event).
     *
     * The sound keeps its last pan and volume if the visual is destroyed.
     */
    public function follow(visual:Visual):Void {

        followed = visual;
        if (player != null) {
            computeDynamics();
            applyAll();
        }

    }

    /**
     * Stops following a visual: the instance gets back the pan and the
     * volume it has without a position.
     */
    public function unfollow():Void {

        followed = null;
        positionVolume = 1;
        positionPan = 0;
        applyVolume();
        applyPan();

    }

    function localParam(name:String):Null<AudioParam> {

        if (localParams == null) return null;
        for (i in 0...localParams.length) {
            if (localParams[i].name == name) return localParams[i];
        }
        return null;

    }

    /**
     * The parameter a curve reads: the one of this instance, else the one
     * of its event, else the one of the mixer.
     */
    function resolveParam(name:String):Null<AudioParam> {

        final own = localParam(name);
        if (own != null) return own;
        for (i in 0...event.params.length) {
            if (event.params[i].name == name) return event.params[i];
        }
        return audio.param(name);

    }

    @:allow(ceramic.Audio)
    function update(delta:Float):Void {

        if (destroyed || player == null) return;
        if (localParams == null && followed == null && event.curves.length == 0) return;

        if (localParams != null) {
            for (i in 0...localParams.length) localParams[i].update(delta);
        }

        final previousVolume = curveVolume * positionVolume;
        final previousPan = curvePan + positionPan;
        final previousPitch = curvePitch;

        computeDynamics();

        if (curveVolume * positionVolume != previousVolume) applyVolume();
        if (curvePan + positionPan != previousPan) applyPan();
        if (curvePitch != previousPitch) applyPitch();

    }

    function computeDynamics():Void {

        curveVolume = 1;
        curvePan = 0;
        curvePitch = 1;

        final curves = event.curves;
        for (i in 0...curves.length) {
            final entry = curves[i];
            final param = resolveParam(entry.param);
            if (param == null) continue;
            final value = entry.curve.evaluate(param.current);
            switch entry.target {
                case 'pan': curvePan += value;
                case 'pitch': curvePitch *= value;
                default: curveVolume *= value;
            }
        }

        if (followed != null && !followed.destroyed) {
            final listener = audio.listener;
            followed.visualToScreen(followed.width * followed.anchorX, followed.height * followed.anchorY, _point);
            final dx = _point.x - listener.x;
            final dy = _point.y - listener.y;

            final half = screen.width * 0.5;
            var side = half > 0 ? dx / half : 0;
            if (side < -1) side = -1;
            if (side > 1) side = 1;
            positionPan = side * event.panAmount;

            if (event.silentDistance > event.fullVolumeDistance) {
                final distance = Math.sqrt(dx * dx + dy * dy);
                var t = (distance - event.fullVolumeDistance) / (event.silentDistance - event.fullVolumeDistance);
                if (t < 0) t = 0;
                if (t > 1) t = 1;
                positionVolume = event.falloff != null ? event.falloff.evaluate(t) : 1 - t;
                if (positionVolume < 0) positionVolume = 0;
            }
            else {
                positionVolume = 1;
            }
        }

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

        return event.volume * volumeFactor * volume * fadeGain * curveVolume * positionVolume;

    }

    inline function effectivePitch():Float {

        return event.pitch * pitchFactor * pitch * curvePitch;

    }

    inline function effectivePan():Float {

        final result = event.pan + pan + curvePan + positionPan;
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

        computeDynamics();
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
