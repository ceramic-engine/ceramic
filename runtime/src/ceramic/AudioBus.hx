package ceramic;

import ceramic.Shortcuts.*;

/**
 * A bus groups sounds so that they can be controlled and filtered together.
 *
 * Every sound plays on a bus. A change made to a bus (volume, pan, pitch,
 * mute, pause, filters) applies right away to the sounds that are playing
 * on it, and to those that will.
 *
 * There is always a master bus, `audio.master`. Every other bus plays into
 * it, so what is set on the master applies to everything that is heard.
 * Busses are created with `audio.createBus()` and are not nested: each one
 * plays directly into the master.
 *
 * ```haxe
 * var music = audio.createBus('music');
 * var sfx = audio.createBus('sfx');
 *
 * assets.sound(Sounds.THEME).bus = music;
 * assets.sound(Sounds.JUMP).bus = sfx;
 *
 * // Options menu
 * music.volume = 0.6;
 * sfx.mute = true;
 * audio.master.volume = 0.8;
 *
 * // Muffle the music while the game is paused
 * var lowPass = new LowPassFilter();
 * lowPass.cutoffFrequency = 800;
 * music.addFilter(lowPass);
 * ```
 *
 * What is heard of a sound is the product of the volumes of its player, of
 * its bus and of the master. Pans are added (and kept between -1 and 1),
 * pitches are multiplied.
 *
 * @see Audio
 * @see Sound
 * @see SoundPlayer
 * @see AudioFilter
 */
class AudioBus extends Entity {

    /**
     * The name of this bus, as given to `audio.createBus()`.
     * The master bus is named `master`.
     */
    public var name(default, null):String;

    /**
     * The number that identifies this bus for the backend. 0 is the master bus.
     */
    public var index(default, null):Int;

    /**
     * `true` if this is the master bus, the one every other bus plays into.
     */
    public var isMaster(get, never):Bool;
    inline function get_isMaster():Bool {
        return index == 0;
    }

    /**
     * Volume of this bus, applied after its filters.
     * 1.0 (the default) leaves the sounds as they are, 0.0 is silence.
     */
    public var volume(default, set):Float = 1;
    function set_volume(volume:Float):Float {
        if (this.volume == volume) return volume;
        this.volume = volume;
        applyVolume();
        return volume;
    }

    /**
     * Pan of this bus, added to the pan of its sounds:
     * -1.0 is left, 0.0 (the default) changes nothing, 1.0 is right.
     */
    public var pan(default, set):Float = 0;
    function set_pan(pan:Float):Float {
        if (this.pan == pan) return pan;
        this.pan = pan;
        applyToPlayers(true, false, false);
        return pan;
    }

    /**
     * Pitch of this bus, multiplied with the pitch of its sounds:
     * 1.0 (the default) changes nothing, 2.0 is twice as fast, 0.5 half as fast.
     */
    public var pitch(default, set):Float = 1;
    function set_pitch(pitch:Float):Float {
        if (this.pitch == pitch) return pitch;
        this.pitch = pitch;
        applyToPlayers(false, true, false);
        return pitch;
    }

    /**
     * When `true`, nothing is heard from this bus. Its sounds keep playing:
     * setting it back to `false` lets them be heard where they are by then.
     */
    public var mute(default, set):Bool = false;
    function set_mute(mute:Bool):Bool {
        if (this.mute == mute) return mute;
        this.mute = mute;
        applyVolume();
        return mute;
    }

    /**
     * When `true`, the sounds of this bus are paused, and a sound started on
     * it stays paused. Setting it back to `false` resumes them, except those
     * that were paused by themselves.
     */
    public var paused(default, set):Bool = false;
    function set_paused(paused:Bool):Bool {
        if (this.paused == paused) return paused;
        this.paused = paused;
        applyToPlayers(false, false, true);
        return paused;
    }

    /**
     * The level of this bus: the highest sample of what left it lately,
     * after its filters and its volume. `0` is silence, `1` full scale,
     * more is a bus that clips. It is read from the audio engine once per
     * frame, whoever asks: a meter and a mixer rule get the same value.
     */
    public var level(get, never):Float;
    function get_level():Float {
        if (destroyed || !audio.ready) return 0;
        // The time of the app moves once, at the very start of a frame:
        // whatever runs during that frame gets the same value
        final now = Timer.now;
        if (levelTime != now) {
            levelTime = now;
            levelValue = app.backend.audio.getBusLevel(index);
        }
        return levelValue;
    }

    var levelTime:Float = -1;

    var levelValue:Float = 0;

    /**
     * The filters of this bus, in the order they process the sound.
     */
    public var filters(get, never):ReadOnlyArray<AudioFilter>;
    inline function get_filters():ReadOnlyArray<AudioFilter> {
        return _filters;
    }

    /**
     * The players of the sounds that are playing or paused on this bus.
     * On the master bus, only those that play directly on it: see
     * `audio.players` for all of them.
     */
    public var players(get, never):ReadOnlyArray<SoundPlayer>;
    inline function get_players():ReadOnlyArray<SoundPlayer> {
        return _players;
    }

    /**
     * What the mixer of the project adds to this bus: the level set in the
     * mixer file, snapshots, ducking and parameter curves. Kept apart from
     * `volume`, `pan` and `pitch`, which stay to the code of the app.
     */
    var mixVolume:Float = 1;

    var mixPan:Float = 0;

    var mixPitch:Float = 1;

    /**
     * The pan given to the sounds of this bus: its own and the one of the mixer.
     */
    @:allow(ceramic.SoundPlayer)
    inline function totalPan():Float {
        return pan + mixPan;
    }

    @:allow(ceramic.SoundPlayer)
    inline function totalPitch():Float {
        return pitch * mixPitch;
    }

    @:allow(ceramic.AudioMixer)
    function setMix(volume:Float, pan:Float, pitch:Float):Void {

        if (destroyed) return;

        if (volume < 0) volume = 0;

        if (mixVolume != volume) {
            mixVolume = volume;
            applyVolume();
        }
        if (mixPan != pan) {
            mixPan = pan;
            applyToPlayers(true, false, false);
        }
        if (mixPitch != pitch) {
            mixPitch = pitch;
            applyToPlayers(false, true, false);
        }

    }

    var _filters:Array<AudioFilter> = [];

    @:allow(ceramic.SoundPlayer)
    var _players:Array<SoundPlayer> = [];

    var volumeTween:Tween = null;

    @:allow(ceramic.Audio)
    private function new(name:String, index:Int) {

        super();

        this.name = name;
        this.index = index;

    }

    /**
     * Adds a filter to this bus: at the end of its filters, or at the
     * given place among them. A filter that is on another bus is moved to
     * this one, and a filter that is on this bus already is moved to the
     * given place.
     * @param filter The filter to add
     * @param place Where the filter goes: `0` is the first one to process
     *              the sound. At the end when not given.
     */
    public function addFilter(filter:AudioFilter, ?place:Int):Void {

        if (destroyed) return;

        if (place != null) {
            // The audio engine only adds a filter at the end of a bus: the
            // ones that come after the new one are taken off and put back
            var at:Int = place;
            if (filter.bus == this) {
                if (_filters.indexOf(filter) == at) return;
                removeFilter(filter);
            }
            if (at < 0) at = 0;
            if (at < _filters.length) {
                final after = _filters.slice(at);
                for (i in 0...after.length) removeFilter(after[i]);
                addFilter(filter);
                for (i in 0...after.length) addFilter(after[i]);
                return;
            }
        }

        if (filter.bus != null) {
            if (filter.bus == this) return;
            filter.bus.removeFilter(filter);
        }

        _filters.push(filter);
        filter.attach(this);

        // Before the backend can be used, the filter is given to it by `backendReady()`
        if (!audio.ready) return;

        app.backend.audio.addFilter(index, filter, @:privateAccess filter.backendReady);

        // The layout of the filters changed: every one of them gets its params again
        for (i in 0..._filters.length) {
            app.backend.audio.filterParamsChanged(index, _filters[i].filterId);
        }

    }

    /**
     * Removes a filter from this bus. Nothing happens if it is not on it.
     * @param filter The filter to remove
     */
    public function removeFilter(filter:AudioFilter):Void {

        final filterIndex = _filters.indexOf(filter);
        if (filterIndex == -1) return;

        filter.detach(this);
        _filters.splice(filterIndex, 1);

        if (!audio.ready) return;

        app.backend.audio.removeFilter(index, filter.filterId);

        for (i in 0..._filters.length) {
            app.backend.audio.filterParamsChanged(index, _filters[i].filterId);
        }

    }

    /**
     * Removes every filter from this bus.
     */
    public function clearFilters():Void {

        while (_filters.length > 0) {
            removeFilter(_filters[_filters.length - 1]);
        }

    }

    /**
     * Stops every sound that is playing or paused on this bus.
     * On the master bus, every sound of every bus is stopped.
     */
    public function stopAll():Void {

        if (isMaster) {
            final all = audio.players;
            var i = all.length - 1;
            while (i >= 0) {
                if (i < all.length) all[i].stop();
                i--;
            }
        }
        else {
            var i = _players.length - 1;
            while (i >= 0) {
                if (i < _players.length) _players[i].stop();
                i--;
            }
        }

    }

    /**
     * Brings the volume of this bus to the given value over a duration.
     * Another call, or setting `volume`, replaces a fade that is running.
     * @param volume The volume to reach
     * @param duration The duration of the fade, in seconds
     */
    public function fadeTo(volume:Float, duration:Float):Void {

        cancelFade();

        if (destroyed) return;

        if (duration <= 0) {
            this.volume = volume;
            return;
        }

        final tween = Tween.start(this, Easing.LINEAR, duration, this.volume, volume, function(value, time) {
            @:bypassAccessor this.volume = value;
            applyVolume();
        });
        volumeTween = tween;
        tween.onceComplete(this, function() {
            if (volumeTween == tween) volumeTween = null;
        });

    }

    function cancelFade():Void {

        if (volumeTween != null) {
            final tween = volumeTween;
            volumeTween = null;
            tween.destroy();
        }

    }

    function applyVolume():Void {

        if (destroyed) return;
        if (!audio.ready) return;

        app.backend.audio.setBusVolume(index, mute ? 0.0 : volume * mixVolume);

    }

    /**
     * Gives the backend what was set on this bus before it could be used.
     */
    function backendReady():Void {

        if (mute || volume != 1 || mixVolume != 1) {
            applyVolume();
        }

        for (i in 0..._filters.length) {
            app.backend.audio.addFilter(index, _filters[i], @:privateAccess _filters[i].backendReady);
        }
        for (i in 0..._filters.length) {
            app.backend.audio.filterParamsChanged(index, _filters[i].filterId);
        }

    }

    function applyToPlayers(pan:Bool, pitch:Bool, paused:Bool):Void {

        // What is set on the master applies to the players of every bus
        final list:ReadOnlyArray<SoundPlayer> = isMaster ? audio.players : _players;

        for (i in 0...list.length) {
            final player = list[i];
            if (pan) player.applyPan();
            if (pitch) player.applyPitch();
            if (paused) player.applyPaused();
        }

    }

    /**
     * Destroys this bus: its sounds are stopped and its filters removed.
     * The master bus cannot be destroyed.
     */
    override function destroy() {

        if (isMaster && !audio.destroyed) {
            // Entity marks it destroyed before we get here: bring it back
            log.warning('The master audio bus cannot be destroyed');
            @:privateAccess _lifecycleState = 0;
            return;
        }

        cancelFade();

        var i = _players.length - 1;
        while (i >= 0) {
            if (i < _players.length) _players[i].stop();
            i--;
        }

        while (_filters.length > 0) {
            removeFilter(_filters[_filters.length - 1]);
        }

        if (!isMaster) {
            if (audio.ready) app.backend.audio.destroyBus(index);
            @:privateAccess audio.busDestroyed(this);
        }

        super.destroy();

    }

}
