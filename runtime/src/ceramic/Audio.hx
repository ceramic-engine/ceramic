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

    /**
     * The banks of audio events that are loaded.
     */
    public var banks(get, never):ReadOnlyArray<AudioBank>;
    inline function get_banks():ReadOnlyArray<AudioBank> {
        return _banks;
    }

    /**
     * Every instance of an audio event that is playing, paused or waiting
     * for the delay of its event, the oldest first.
     */
    public var instances(get, never):ReadOnlyArray<AudioEventInstance>;
    inline function get_instances():ReadOnlyArray<AudioEventInstance> {
        return _instances;
    }

    /**
     * How many sounds can play at once. When that many are playing, an
     * audio event only starts by stopping an instance of an event whose
     * priority is not higher than its own, the oldest of the lowest
     * priority first. Sounds played with `sound.play()` count, but are
     * never refused nor stopped by this limit.
     */
    public var maxVoices:Int = 64;

    /**
     * The mixer of the project, once its `.mixer` file is loaded.
     */
    public var mixer(default, null):AudioMixer = null;

    /**
     * The point of the screen sounds that follow a visual are heard from:
     * its center, unless the listener was told to follow a visual.
     */
    public var listener(default, null):AudioListener;

    /**
     * The parameters the code can set: those the mixer declares, and those
     * that were set without being declared.
     */
    public var params(get, never):ReadOnlyArray<AudioParam>;
    inline function get_params():ReadOnlyArray<AudioParam> {
        return _params;
    }

    var _params:Array<AudioParam> = [];

    var _banks:Array<AudioBank> = [];

    @:allow(ceramic.AudioEventInstance)
    var _instances:Array<AudioEventInstance> = [];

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

        listener = new AudioListener();

    }

    @:allow(ceramic.App)
    function backendReady():Void {

        ready = true;

        app.backend.audio.bindComplete(handleBackendComplete);

        app.onUpdate(this, update);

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

    /**
     * Gets a loaded bank of audio events from its name.
     * @param name The name of the bank, which is the name of its asset
     * @return The bank, or `null` if none with that name is loaded
     */
    public function bank(name:String):Null<AudioBank> {

        for (i in 0..._banks.length) {
            final bank = _banks[i];
            if (bank.name == name) return bank;
        }

        return null;

    }

    /**
     * Gets an audio event from the name of its bank and its own name.
     * @return The event, or `null` if the bank is not loaded or has no
     *         event with that name
     */
    public function event(bank:String, name:String):Null<AudioEvent> {

        final loaded = this.bank(bank);
        return loaded != null ? loaded.event(name) : null;

    }

    /**
     * Plays an audio event.
     *
     * ```haxe
     * audio.play(Banks.PLAYER.FOOTSTEP);
     * ```
     *
     * @param id The event, from the constants generated for the project or
     *           from `new AudioEventId(bank, name)`
     * @return The instance that plays. When nothing can play (the bank is
     *         not loaded, the event does not exist or refuses to play now),
     *         the instance is over already: its `state` is `STOPPED`.
     */
    public function play(id:AudioEventId):AudioEventInstance {

        final found = event(id.bank, id.name);

        if (found == null) {
            log.warning('Audio event not found: ${id.bank}/${id.name}' + (bank(id.bank) == null ? ' (bank ${id.bank} is not loaded)' : ''));
            return @:privateAccess new AudioEventInstance(missingEvent(), null, 1, 1, 0);
        }

        return found.play();

    }

    /**
     * Whether the audio engine of this target keeps time to the sample:
     * sounds started in a batch start together, a sound can start at a
     * time of the audio clock, and a loop region is followed without a gap.
     */
    public var preciseTiming(get, never):Bool;
    function get_preciseTiming():Bool {
        return ready && app.backend.audio.supportsPreciseTiming();
    }

    /**
     * The time of the audio clock, in seconds: what `sound.playAt()` refers
     * to. It moves forward as sound is produced, by steps of one audio
     * block, so it is not the time of the app.
     */
    public var time(get, never):Float;
    function get_time():Float {
        return ready ? app.backend.audio.getTime() : 0;
    }

    /**
     * Runs a function as a batch: the sounds it plays start together, on
     * the same sample, and what it changes on sounds that are playing is
     * heard from the same instant on.
     *
     * ```haxe
     * audio.batch(() -> {
     *     drums.play(0, true);
     *     bass.play(0, true);
     * });
     * ```
     *
     * Keep what the function does short: on some targets the audio engine
     * waits for the end of the batch.
     */
    public function batch(run:()->Void):Void {

        beginBatch();
        try {
            run();
        }
        catch (e:Dynamic) {
            endBatch();
            throw e;
        }
        endBatch();

    }

    /**
     * Starts a batch (see `batch()`). Every `beginBatch()` needs its
     * `endBatch()`. Batches can be nested.
     */
    public function beginBatch():Void {

        if (ready) app.backend.audio.beginBatch();

    }

    public function endBatch():Void {

        if (ready) app.backend.audio.endBatch();

    }

    /**
     * Gets a parameter from its name.
     * @return The parameter, or `null` if it was neither declared by the
     *         mixer nor set
     */
    public function param(name:String):Null<AudioParam> {

        for (i in 0..._params.length) {
            if (_params[i].name == name) return _params[i];
        }
        return null;

    }

    /**
     * Sets a parameter: what follows it (the level of a layer, the cutoff
     * of a filter...) moves to its new value, at the speed the mixer gives
     * to the parameter. A parameter the mixer does not declare is created,
     * from 0 to 1.
     *
     * ```haxe
     * audio.setParam(Params.INTENSITY, 0.8);
     * ```
     */
    public function setParam(name:String, value:Float):Void {

        var found = param(name);
        if (found == null) found = createParam(name);
        found.value = value;

    }

    /**
     * Gets the value a parameter was given.
     * @return The value, or `0` if the parameter does not exist
     */
    public function getParam(name:String):Float {

        final found = param(name);
        return found != null ? found.value : 0;

    }

    /**
     * Gets a snapshot of the mixer from its name.
     *
     * ```haxe
     * audio.snapshot(Snapshots.PAUSED).apply();
     * ```
     *
     * @return The snapshot. When the mixer is not loaded or has no snapshot
     *         with that name, a snapshot that changes nothing, so the call
     *         can be chained without a check.
     */
    public function snapshot(name:String):AudioSnapshot {

        final found = mixer != null ? mixer.snapshot(name) : null;
        if (found != null) return found;

        log.warning('Audio snapshot not found: $name' + (mixer == null ? ' (no mixer is loaded)' : ''));
        return @:privateAccess new AudioSnapshot(name);

    }

    @:allow(ceramic.AudioMixer)
    function createParam(name:String):AudioParam {

        final created = new AudioParam(name);
        _params.push(created);
        return created;

    }

    @:allow(ceramic.AudioMixer)
    function removeParam(name:String):Void {

        final found = param(name);
        if (found != null) _params.remove(found);

    }

    @:allow(ceramic.AudioMixer)
    function mixerCreated(mixer:AudioMixer):Void {

        if (this.mixer != null && this.mixer != mixer) {
            log.warning('An audio mixer is loaded already: the new one (${mixer.name}) takes its place');
            final previous = this.mixer;
            this.mixer = null;
            previous.destroy();
        }
        this.mixer = mixer;

    }

    @:allow(ceramic.AudioMixer)
    function mixerDestroyed(mixer:AudioMixer):Void {

        if (this.mixer == mixer) this.mixer = null;

    }

    /**
     * Every frame: parameters move to their value, the mixer follows its
     * snapshots and what is playing, events follow their parameters and
     * the visual they are attached to.
     */
    function update(delta:Float):Void {

        for (i in 0..._params.length) {
            _params[i].update(delta);
        }

        if (mixer != null) mixer.update(delta);

        var i = 0;
        while (i < _instances.length) {
            final instance = _instances[i];
            @:privateAccess instance.update(delta);
            // An instance can end during its update
            if (i < _instances.length && _instances[i] == instance) i++;
        }

    }

    var _missingEvent:AudioEvent = null;

    /**
     * The event of an instance that plays nothing because its event was not found
     */
    function missingEvent():AudioEvent {

        if (_missingEvent == null) _missingEvent = new AudioEvent('');
        return _missingEvent;

    }

    @:allow(ceramic.AudioBank)
    function bankCreated(bank:AudioBank):Void {

        final previous = this.bank(bank.name);
        if (previous != null) {
            log.warning('An audio bank named "${bank.name}" is loaded already: the new one takes its place');
            _banks.remove(previous);
        }
        _banks.push(bank);

    }

    @:allow(ceramic.AudioBank)
    function bankDestroyed(bank:AudioBank):Void {

        _banks.remove(bank);

    }

    /**
     * Tells whether a sound of the given priority can start, and stops an
     * instance of an event to make room for it when `maxVoices` sounds play.
     */
    @:allow(ceramic.AudioEvent)
    function makeRoomForVoice(priority:Int):Bool {

        if (maxVoices <= 0 || _players.length < maxVoices) return true;

        var victim:AudioEventInstance = null;
        for (i in 0..._instances.length) {
            final instance = _instances[i];
            if (instance.player == null) continue;
            if (victim == null || instance.event.priority < victim.event.priority) victim = instance;
        }

        if (victim == null || victim.event.priority > priority) return false;

        victim.stop(0);
        return true;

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

        if (mixer != null) {
            final toDestroy = mixer;
            mixer = null;
            toDestroy.destroy();
        }

        i = _banks.length - 1;
        while (i >= 0) {
            if (i < _banks.length) _banks[i].destroy();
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
