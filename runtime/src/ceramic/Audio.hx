package ceramic;

import ceramic.Shortcuts.*;

/**
 * Main audio system manager for Ceramic.
 *
 * Sounds play on busses. `audio.master` is the bus every other bus plays
 * into, and `audio.createBus()` creates the busses a project needs (music,
 * effects, voices...). A bus carries a volume, a pan, a pitch, a mute and a
 * pause state, and filters: changing any of them applies right away to the
 * sounds that are playing on it.
 *
 * This class is automatically instantiated by the App and should be
 * accessed via `app.audio` (or the `audio` shortcut).
 *
 * ```haxe
 * // Volume of everything
 * audio.master.volume = 0.8;
 *
 * // A bus for the music, with a low-pass filter
 * var music = audio.createBus('music');
 * var filter = new LowPassFilter();
 * filter.cutoffFrequency = 1000;
 * music.addFilter(filter);
 *
 * // Play a sound on that bus
 * var sound = assets.sound('theme');
 * sound.bus = music;
 * var player = sound.play(0, true);
 *
 * // Later, from anywhere
 * audio.bus('music').fadeTo(0, 2.0);
 * ```
 *
 * @see AudioBus
 * @see AudioFilter
 * @see Sound
 * @see SoundPlayer
 */
class Audio extends Entity {

    /**
     * The master bus: every other bus plays into it, and a sound that was
     * not given a bus plays directly on it. Its volume, pan, pitch, mute,
     * pause state and filters apply to everything that is heard.
     */
    public var master(default, null):AudioBus;

    /**
     * Every bus, the master bus first.
     */
    public var buses(get, never):ReadOnlyArray<AudioBus>;
    inline function get_buses():ReadOnlyArray<AudioBus> {
        return _buses;
    }

    /**
     * The players of every sound that is playing or paused, on any bus.
     */
    public var players(get, never):ReadOnlyArray<SoundPlayer>;
    inline function get_players():ReadOnlyArray<SoundPlayer> {
        return _players;
    }

    var _buses:Array<AudioBus> = [];

    @:allow(ceramic.SoundPlayer)
    var _players:Array<SoundPlayer> = [];

    /**
     * Bus numbers of destroyed busses, given again to the next ones
     */
    var freeBusIndexes:Array<Int> = [];

    var nextBusIndex:Int = 1;

    /**
     * `true` once the backend can be used. Until then, what is set on a bus
     * is kept and given to the backend when it is ready.
     */
    @:allow(ceramic.AudioBus)
    @:allow(ceramic.AudioFilter)
    @:allow(ceramic.SoundPlayer)
    var ready(default, null):Bool = false;

    @:allow(ceramic.App)
    private function new() {

        super();

        master = new AudioBus('master', 0);
        _buses.push(master);

    }

    @:allow(ceramic.App)
    function backendReady():Void {

        ready = true;

        app.backend.audio.bindComplete(handleBackendComplete);

        // What was set on the busses before the backend could be used
        for (i in 0..._buses.length) {
            @:privateAccess _buses[i].backendReady();
        }

    }

    /**
     * Creates a bus. It plays into the master bus.
     * @param name The name of the bus, to get it back with `audio.bus(name)`
     * @return The new bus
     * @throws String if a bus with that name already exists
     */
    public function createBus(name:String):AudioBus {

        if (name == null) {
            throw 'Cannot create an audio bus without a name';
        }

        if (bus(name) != null) {
            throw 'An audio bus named "$name" already exists';
        }

        var index:Int;
        if (freeBusIndexes.length > 0) {
            index = freeBusIndexes[freeBusIndexes.length - 1];
            freeBusIndexes.resize(freeBusIndexes.length - 1);
        }
        else {
            index = nextBusIndex++;
        }

        final bus = new AudioBus(name, index);
        _buses.push(bus);

        return bus;

    }

    /**
     * Gets a bus from its name.
     * @param name The name given to `createBus()`, or `master`
     * @return The bus, or `null` if there is none with that name
     */
    public function bus(name:String):Null<AudioBus> {

        for (i in 0..._buses.length) {
            final bus = _buses[i];
            if (bus.name == name) return bus;
        }

        return null;

    }

    @:allow(ceramic.AudioBus)
    function busDestroyed(bus:AudioBus):Void {

        if (_buses.remove(bus)) {
            freeBusIndexes.push(bus.index);
        }

    }

    /**
     * Called by the backend when a sound that does not loop reached its end.
     */
    function handleBackendComplete(handle:backend.AudioHandle):Void {

        for (i in 0..._players.length) {
            final player = _players[i];
            if (@:privateAccess player.handle == handle) {
                @:privateAccess player.backendComplete();
                break;
            }
        }

    }

    override function destroy() {

        var i = _players.length - 1;
        while (i >= 0) {
            if (i < _players.length) _players[i].stop();
            i--;
        }

        i = _buses.length - 1;
        while (i >= 0) {
            if (i < _buses.length) _buses[i].destroy();
            i--;
        }

        super.destroy();

    }

}
