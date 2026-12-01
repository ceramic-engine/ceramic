package ceramic;

import ceramic.AudioSnapshot.AudioSnapshotBus;
import ceramic.Shortcuts.*;
import tracker.Observable;

/**
 * The mixer of a project: the content of its `.mixer` file.
 *
 * The mixer says which busses exist, at which level they play, which
 * filters they have, which parameters the code can set, which snapshots it
 * can apply, and which bus gets lower while others play. Loading it sets
 * all of this up on `audio`:
 *
 * ```haxe
 * assets.add(Mixers.MAIN);
 * assets.onceComplete(this, success -> {
 *     audio.setParam(Params.INTENSITY, 0.8);
 *     audio.snapshot(Snapshots.PAUSED).apply();
 * });
 * ```
 *
 * What the mixer does to a bus is kept apart from the `volume`, `pan` and
 * `pitch` of that bus, which stay to the code: the volume of the music set
 * in an options menu and the level the mixer gives to the music multiply.
 *
 * @see AudioMixerAsset
 * @see AudioSnapshot
 * @see AudioParam
 */
class AudioMixer extends Entity implements Observable {

    /**
     * The name of the mixer, which is the name of its asset.
     */
    public var name(default, null):String;

    /**
     * The asset this mixer was loaded from, if any.
     */
    public var asset:AudioMixerAsset = null;

    /**
     * Goes up by one each time the content of the mixer changes: when its
     * file is loaded again after a change on disk, for instance.
     */
    @observe public var revision:Int = 0;

    /**
     * The snapshots of the mixer, in the order of its file, which is the
     * order they are blended in.
     */
    public var snapshots(get, never):ReadOnlyArray<AudioSnapshot>;
    inline function get_snapshots():ReadOnlyArray<AudioSnapshot> {
        return _snapshots;
    }

    /**
     * The names of the busses of the mixer, in the order of its file.
     */
    public var busNames(get, never):ReadOnlyArray<String>;
    function get_busNames():ReadOnlyArray<String> {
        final result:Array<String> = [];
        for (i in 0...entries.length) result.push(entries[i].name);
        return result;
    }

    /**
     * The names of the parameters the mixer declares, in the order of its file.
     */
    public var paramNames(get, never):ReadOnlyArray<String>;
    inline function get_paramNames():ReadOnlyArray<String> {
        return _paramNames;
    }

    /**
     * When it names busses, only these are heard (and the master bus).
     * A tool uses it to listen to a bus alone.
     */
    public var solo:Array<String> = [];

    var _snapshots:Array<AudioSnapshot> = [];

    var _paramNames:Array<String> = [];

    var entries:Array<AudioMixerBus> = [];

    var curves:Array<AudioMixerCurve> = [];

    /** Busses this mixer created: they go with it */
    var createdBuses:Array<String> = [];

    public function new(name:String) {

        super();

        this.name = name;

        @:privateAccess audio.mixerCreated(this);

    }

    /**
     * Gets a snapshot from its name.
     * @return The snapshot, or `null` if the mixer has none with that name
     */
    public function snapshot(name:String):Null<AudioSnapshot> {

        for (i in 0..._snapshots.length) {
            if (_snapshots[i].name == name) return _snapshots[i];
        }
        return null;

    }

    /**
     * The filter a bus of the mixer has under the given id.
     * @return The filter, or `null` if the bus has none with that id
     */
    public function filter(bus:String, id:String):Null<AudioFilter> {

        final entry = entryOf(bus);
        if (entry == null) return null;
        final item = entry.filterOf(id);
        return item != null ? item.filter : null;

    }

    function entryOf(name:String):Null<AudioMixerBus> {

        for (i in 0...entries.length) {
            if (entries[i].name == name) return entries[i];
        }
        return null;

    }

/// Reading the file

    /**
     * Reads the mixer from the data of a `.mixer` file:
     *
     * ```json
     * {
     *     "version": 1,
     *     "buses": [
     *         { "name": "master", "filters": [ { "id": "limit", "type": "LowPass", "params": { "cutoffFrequency": 18000 } } ] },
     *         { "name": "music", "volume": 0.7, "duck": { "by": ["voices", "sfx"], "to": 0.35, "attack": 0.1, "release": 0.6, "threshold": 0.05 } },
     *         { "name": "sfx" },
     *         { "name": "voices" }
     *     ],
     *     "params": [ { "name": "intensity", "min": 0, "max": 1, "value": 0, "speed": 0.5 } ],
     *     "curves": [ { "param": "intensity", "bus": "music", "target": "volume", "points": [[0, 0.5], [1, 1]] } ],
     *     "snapshots": [
     *         { "name": "paused", "fadeIn": 0.4, "fadeOut": 0.25, "buses": [ { "bus": "music", "volume": 0.4 }, { "bus": "sfx", "mute": true } ] }
     *     ]
     * }
     * ```
     *
     * What exists already keeps its identity and its state: a snapshot that
     * is applied stays applied, a parameter keeps its value, a filter that
     * did not change keeps processing.
     */
    public function apply(data:Dynamic):Void {

        applyParams(listOf(data, 'params'));
        applyBuses(listOf(data, 'buses'));
        applySnapshots(listOf(data, 'snapshots'));
        applyCurves(listOf(data, 'curves'));

        revision++;

        // What the file says is heard without waiting for the next frame
        update(0);

    }

    function applyParams(list:Array<Dynamic>):Void {

        final names:Array<String> = [];
        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            final paramName = stringOf(item, 'name', null);
            if (paramName == null || names.indexOf(paramName) != -1) continue;
            names.push(paramName);
            var param = audio.param(paramName);
            final isNew = param == null;
            if (isNew) param = @:privateAccess audio.createParam(paramName);
            // A parameter that exists already keeps its value: the code may have set it before the mixer was loaded
            param.apply(item, isNew);
        }

        for (i in 0..._paramNames.length) {
            if (names.indexOf(_paramNames[i]) == -1) {
                @:privateAccess audio.removeParam(_paramNames[i]);
            }
        }

        _paramNames = names;

    }

    function applyBuses(list:Array<Dynamic>):Void {

        final newEntries:Array<AudioMixerBus> = [];

        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            final busName = stringOf(item, 'name', null);
            if (busName == null) continue;

            var exists = false;
            for (j in 0...newEntries.length) {
                if (newEntries[j].name == busName) exists = true;
            }
            if (exists) {
                log.warning('Audio mixer $name: bus $busName is there twice, the second one is ignored');
                continue;
            }

            var entry = entryOf(busName);
            if (entry == null) entry = new AudioMixerBus(busName);

            entry.volume = floatOf(item, 'volume', 1);
            entry.pan = floatOf(item, 'pan', 0);
            entry.pitch = floatOf(item, 'pitch', 1);
            entry.mute = Reflect.field(item, 'mute') == true;

            final duck:Dynamic = Reflect.field(item, 'duck');
            entry.duckBy = [];
            if (duck != null) {
                final by = listOf(duck, 'by');
                for (j in 0...by.length) {
                    if (Std.isOfType(by[j], String)) entry.duckBy.push(by[j]);
                }
                entry.duckTo = floatOf(duck, 'to', 1);
                entry.duckThreshold = floatOf(duck, 'threshold', 0);
                entry.duckAttack = floatOf(duck, 'attack', 0);
                entry.duckRelease = floatOf(duck, 'release', 0);
            }
            if (entry.duckBy.length == 0) entry.duckGain = 1;

            if (audio.bus(busName) == null) {
                audio.createBus(busName);
                createdBuses.push(busName);
            }

            applyFilters(entry, listOf(item, 'filters'));

            newEntries.push(entry);
        }

        // Busses that left the file
        for (i in 0...entries.length) {
            final previous = entries[i];
            if (newEntries.indexOf(previous) == -1) {
                releaseEntry(previous);
            }
        }

        entries = newEntries;

    }

    function applyFilters(entry:AudioMixerBus, list:Array<Dynamic>):Void {

        final bus = audio.bus(entry.name);
        final newFilters:Array<AudioMixerFilter> = [];

        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            final type = stringOf(item, 'type', null);
            if (type == null) continue;
            final id = stringOf(item, 'id', type + '#' + i);

            var duplicate = false;
            for (j in 0...newFilters.length) {
                if (newFilters[j].id == id) duplicate = true;
            }
            if (duplicate) {
                log.warning('Audio mixer $name: bus ${entry.name} has two filters with the id $id, the second one is ignored');
                continue;
            }

            var filterEntry = entry.filterOf(id);
            if (filterEntry != null && filterEntry.type != type) filterEntry = null;

            if (filterEntry == null) {
                final filter = AudioFilterTypes.create(type);
                if (filter == null) {
                    log.warning('Audio mixer $name: unknown filter type $type on bus ${entry.name} (see AudioFilterTypes.register)');
                    continue;
                }
                filterEntry = new AudioMixerFilter(id, type, filter);
            }

            filterEntry.active = Reflect.field(item, 'active') != false;

            // Values of the file, then the defaults of the filter for what it does not give
            filterEntry.paramNames = [];
            filterEntry.paramValues = [];
            final rawParams:Dynamic = Reflect.field(item, 'params');
            final names = filterEntry.filter.paramNames();
            for (j in 0...names.length) {
                final paramName = names[j];
                final value = floatOf(rawParams, paramName, filterEntry.defaults[j]);
                filterEntry.paramNames.push(paramName);
                filterEntry.paramValues.push(value);
            }

            newFilters.push(filterEntry);
        }

        // Filters that left the file
        for (i in 0...entry.filters.length) {
            final previous = entry.filters[i];
            if (newFilters.indexOf(previous) == -1) {
                if (bus != null) bus.removeFilter(previous.filter);
                previous.filter.destroy();
            }
        }

        entry.filters = newFilters;

        if (bus != null) syncChain(entry, bus);

    }

    /**
     * Makes the filters of a bus the active ones of the mixer, in its
     * order. Filters the code added to the bus are left where they are.
     */
    function syncChain(entry:AudioMixerBus, bus:AudioBus):Void {

        final wanted:Array<AudioFilter> = [];
        for (i in 0...entry.filters.length) {
            if (entry.filters[i].active) wanted.push(entry.filters[i].filter);
        }

        final current:Array<AudioFilter> = [];
        final busFilters = bus.filters;
        for (i in 0...busFilters.length) {
            if (entry.owns(busFilters[i])) current.push(busFilters[i]);
        }

        var same = wanted.length == current.length;
        if (same) {
            for (i in 0...wanted.length) {
                if (wanted[i] != current[i]) {
                    same = false;
                    break;
                }
            }
        }
        if (same) return;

        // A filter can only be added at the end of a bus: the ones of the mixer are put again in order
        for (i in 0...current.length) bus.removeFilter(current[i]);
        for (i in 0...wanted.length) bus.addFilter(wanted[i]);

        // Their params are given again
        for (i in 0...entry.filters.length) entry.filters[i].applied = null;

    }

    function applySnapshots(list:Array<Dynamic>):Void {

        final newSnapshots:Array<AudioSnapshot> = [];

        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            final snapshotName = stringOf(item, 'name', null);
            if (snapshotName == null) continue;

            var exists = false;
            for (j in 0...newSnapshots.length) {
                if (newSnapshots[j].name == snapshotName) exists = true;
            }
            if (exists) continue;

            var found = snapshot(snapshotName);
            if (found == null) {
                found = @:privateAccess new AudioSnapshot(snapshotName);
                @:privateAccess found.mixer = this;
            }

            found.fadeIn = floatOf(item, 'fadeIn', 0);
            found.fadeOut = floatOf(item, 'fadeOut', 0);

            final buses:Array<AudioSnapshotBus> = [];
            final rawBuses = listOf(item, 'buses');
            for (j in 0...rawBuses.length) {
                final rawBus:Dynamic = rawBuses[j];
                final busName = stringOf(rawBus, 'bus', null);
                if (busName == null) continue;
                final snapshotBus = new AudioSnapshotBus(busName);
                snapshotBus.volume = nullableFloatOf(rawBus, 'volume');
                snapshotBus.pan = nullableFloatOf(rawBus, 'pan');
                snapshotBus.pitch = nullableFloatOf(rawBus, 'pitch');
                final rawMute:Dynamic = Reflect.field(rawBus, 'mute');
                if (rawMute != null) snapshotBus.mute = rawMute == true;
                final rawFilters = listOf(rawBus, 'filters');
                for (k in 0...rawFilters.length) {
                    final rawFilter:Dynamic = rawFilters[k];
                    final filterId = stringOf(rawFilter, 'id', null);
                    final rawParams:Dynamic = rawFilter != null ? Reflect.field(rawFilter, 'params') : null;
                    if (filterId == null || rawParams == null) continue;
                    for (paramName in Reflect.fields(rawParams)) {
                        final value = nullableFloatOf(rawParams, paramName);
                        if (value == null) continue;
                        snapshotBus.filterIds.push(filterId);
                        snapshotBus.filterParams.push(paramName);
                        snapshotBus.filterValues.push(value);
                    }
                }
                buses.push(snapshotBus);
            }
            found.buses = buses;

            newSnapshots.push(found);
        }

        _snapshots = newSnapshots;

    }

    function applyCurves(list:Array<Dynamic>):Void {

        final newCurves:Array<AudioMixerCurve> = [];

        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            final paramName = stringOf(item, 'param', null);
            final busName = stringOf(item, 'bus', null);
            final target = stringOf(item, 'target', null);
            final curve = AudioCurve.fromData(item != null ? Reflect.field(item, 'points') : null);
            if (paramName == null || busName == null || target == null || curve == null) continue;

            final entry = new AudioMixerCurve();
            entry.param = paramName;
            entry.bus = busName;
            entry.curve = curve;
            switch target {
                case 'volume': entry.kind = 0;
                case 'pan': entry.kind = 1;
                case 'pitch': entry.kind = 2;
                default:
                    final dot = target.indexOf('.');
                    if (dot <= 0) continue;
                    entry.kind = 3;
                    entry.filterId = target.substring(0, dot);
                    entry.filterParam = target.substring(dot + 1);
            }
            newCurves.push(entry);
        }

        curves = newCurves;

    }

/// Every frame

    /**
     * Brings the busses to what the mixer says now: its file, the weight of
     * its snapshots, the value of its parameters, what is playing.
     */
    @:allow(ceramic.Audio)
    function update(delta:Float):Void {

        if (destroyed) return;

        for (i in 0..._snapshots.length) {
            _snapshots[i].update(delta);
        }

        for (i in 0...entries.length) {
            final entry = entries[i];
            final bus = audio.bus(entry.name);
            if (bus == null) continue;

            var volume = entry.mute ? 0.0 : entry.volume;
            var pan = entry.pan;
            var pitch = entry.pitch;

            // Snapshots, in the order of the file
            for (j in 0..._snapshots.length) {
                final snapshot = _snapshots[j];
                final weight = snapshot.weight;
                if (weight <= 0) continue;
                final change = snapshot.busOf(entry.name);
                if (change == null) continue;

                if (change.mute != null) {
                    final target:Float = change.mute ? 0.0 : (change.volume != null ? change.volume : entry.volume);
                    volume += (target - volume) * weight;
                }
                else if (change.volume != null) {
                    final target:Float = change.volume;
                    volume += (target - volume) * weight;
                }
                if (change.pan != null) {
                    final target:Float = change.pan;
                    pan += (target - pan) * weight;
                }
                if (change.pitch != null) {
                    final target:Float = change.pitch;
                    pitch += (target - pitch) * weight;
                }
            }

            // Parameter curves
            for (j in 0...curves.length) {
                final curve = curves[j];
                if (curve.kind == 3 || curve.bus != entry.name) continue;
                final param = audio.param(curve.param);
                if (param == null) continue;
                final value = curve.curve.evaluate(param.current);
                switch curve.kind {
                    case 0: volume *= value;
                    case 1: pan += value;
                    default: pitch *= value;
                }
            }

            // Ducking: lower while a sound plays on one of the busses that command it
            if (entry.duckBy.length > 0) {
                var playing = false;
                for (j in 0...entry.duckBy.length) {
                    final by = audio.bus(entry.duckBy[j]);
                    if (by == null || by == bus) continue;
                    if (entry.duckThreshold > 0) {
                        // By what is really heard on the bus, not by a sound being there
                        if (by.level >= entry.duckThreshold) {
                            playing = true;
                            break;
                        }
                        continue;
                    }
                    final players = by.players;
                    for (k in 0...players.length) {
                        if (players[k].state == PLAYING) {
                            playing = true;
                            break;
                        }
                    }
                    if (playing) break;
                }
                final target = playing ? entry.duckTo : 1.0;
                if (entry.duckGain != target) {
                    final duration = playing ? entry.duckAttack : entry.duckRelease;
                    final range = Math.abs(1.0 - entry.duckTo);
                    if (duration <= 0 || range <= 0) {
                        entry.duckGain = target;
                    }
                    else {
                        final step = range * delta / duration;
                        if (entry.duckGain < target) {
                            entry.duckGain += step;
                            if (entry.duckGain > target) entry.duckGain = target;
                        }
                        else {
                            entry.duckGain -= step;
                            if (entry.duckGain < target) entry.duckGain = target;
                        }
                    }
                }
                volume *= entry.duckGain;
            }

            if (solo.length > 0 && !bus.isMaster && solo.indexOf(entry.name) == -1) {
                volume = 0;
            }

            @:privateAccess bus.setMix(volume, pan, pitch);

            updateFilters(entry);
        }

    }

    function updateFilters(entry:AudioMixerBus):Void {

        for (i in 0...entry.filters.length) {
            final filterEntry = entry.filters[i];
            if (!filterEntry.active) continue;

            final count = filterEntry.paramNames.length;
            if (filterEntry.applied == null) {
                filterEntry.applied = [];
                for (j in 0...count) filterEntry.applied.push(Math.NaN);
            }

            var acquired = false;

            for (j in 0...count) {
                final paramName = filterEntry.paramNames[j];
                var value = filterEntry.paramValues[j];

                for (k in 0..._snapshots.length) {
                    final snapshot = _snapshots[k];
                    final weight = snapshot.weight;
                    if (weight <= 0) continue;
                    final change = snapshot.busOf(entry.name);
                    if (change == null) continue;
                    for (l in 0...change.filterIds.length) {
                        if (change.filterIds[l] == filterEntry.id && change.filterParams[l] == paramName) {
                            value += (change.filterValues[l] - value) * weight;
                        }
                    }
                }

                for (k in 0...curves.length) {
                    final curve = curves[k];
                    if (curve.kind != 3 || curve.bus != entry.name || curve.filterId != filterEntry.id || curve.filterParam != paramName) continue;
                    final param = audio.param(curve.param);
                    if (param != null) value = curve.curve.evaluate(param.current);
                }

                if (filterEntry.applied[j] != value) {
                    if (!acquired) {
                        filterEntry.filter.acquireParams();
                        acquired = true;
                    }
                    filterEntry.filter.setParam(paramName, value);
                    filterEntry.applied[j] = value;
                }
            }

            if (acquired) filterEntry.filter.releaseParams();
        }

    }

/// Lifecycle

    /**
     * A bus leaves the mixer: it gets back what it had before.
     */
    function releaseEntry(entry:AudioMixerBus):Void {

        final bus = audio.bus(entry.name);

        for (i in 0...entry.filters.length) {
            final filterEntry = entry.filters[i];
            if (bus != null) bus.removeFilter(filterEntry.filter);
            filterEntry.filter.destroy();
        }
        entry.filters = [];

        if (bus != null) {
            @:privateAccess bus.setMix(1, 0, 1);
            if (createdBuses.remove(entry.name) && !bus.isMaster) {
                bus.destroy();
            }
        }

    }

    override function destroy() {

        if (!audio.destroyed) {
            for (i in 0...entries.length) {
                releaseEntry(entries[i]);
            }
            for (i in 0..._paramNames.length) {
                @:privateAccess audio.removeParam(_paramNames[i]);
            }
        }
        entries = [];
        _paramNames = [];
        _snapshots = [];

        @:privateAccess audio.mixerDestroyed(this);

        super.destroy();

        if (asset != null) {
            final toDestroy = asset;
            asset = null;
            toDestroy.destroy();
        }

    }

/// Reading helpers

    static function listOf(data:Dynamic, field:String):Array<Dynamic> {

        final raw:Dynamic = data != null ? Reflect.field(data, field) : null;
        if (raw == null || !Std.isOfType(raw, Array)) return [];
        return raw;

    }

    static function stringOf(data:Dynamic, field:String, fallback:String):String {

        final raw:Dynamic = data != null ? Reflect.field(data, field) : null;
        if (raw == null || !Std.isOfType(raw, String)) return fallback;
        final result:String = raw;
        return result.length == 0 ? fallback : result;

    }

    static function floatOf(data:Dynamic, field:String, fallback:Float):Float {

        final value = nullableFloatOf(data, field);
        return value != null ? value : fallback;

    }

    static function nullableFloatOf(data:Dynamic, field:String):Null<Float> {

        final raw:Dynamic = data != null ? Reflect.field(data, field) : null;
        if (raw == null) return null;
        if (Std.isOfType(raw, Bool)) return raw == true ? 1.0 : 0.0;
        if (Std.isOfType(raw, Float) || Std.isOfType(raw, Int)) {
            final result:Float = raw;
            return Math.isNaN(result) ? null : result;
        }
        return null;

    }

}

/**
 * What the mixer says about one bus
 */
private class AudioMixerBus {

    public var name:String;

    public var volume:Float = 1;

    public var pan:Float = 0;

    public var pitch:Float = 1;

    public var mute:Bool = false;

    public var filters:Array<AudioMixerFilter> = [];

    public var duckBy:Array<String> = [];

    public var duckTo:Float = 1;

    public var duckAttack:Float = 0;

    public var duckRelease:Float = 0;

    /** The level of a bus that commands the ducking from which it starts. 0: as soon as a sound plays on it */
    public var duckThreshold:Float = 0;

    /** Where the ducking is now: 1 when nothing lowers the bus */
    public var duckGain:Float = 1;

    public function new(name:String) {

        this.name = name;

    }

    public function filterOf(id:String):Null<AudioMixerFilter> {

        for (i in 0...filters.length) {
            if (filters[i].id == id) return filters[i];
        }
        return null;

    }

    public function owns(filter:AudioFilter):Bool {

        for (i in 0...filters.length) {
            if (filters[i].filter == filter) return true;
        }
        return false;

    }

}

/**
 * A filter the mixer puts on a bus
 */
private class AudioMixerFilter {

    public var id:String;

    public var type:String;

    public var filter:AudioFilter;

    public var active:Bool = true;

    /** The values a new filter of this type has */
    public var defaults:Array<Float> = [];

    /** The params of the filter and the value the file gives to each */
    public var paramNames:Array<String> = [];

    public var paramValues:Array<Float> = [];

    /** The values given to the filter last, or `null` when all of them are to give again */
    public var applied:Array<Float> = null;

    public function new(id:String, type:String, filter:AudioFilter) {

        this.id = id;
        this.type = type;
        this.filter = filter;

        final names = filter.paramNames();
        for (i in 0...names.length) {
            defaults.push(filter.getParam(names[i]));
        }

    }

}

/**
 * A curve from a parameter to a setting of a bus
 */
private class AudioMixerCurve {

    public var param:String;

    public var bus:String;

    /** 0 volume, 1 pan, 2 pitch, 3 a param of a filter */
    public var kind:Int = 0;

    public var filterId:String = null;

    public var filterParam:String = null;

    public var curve:AudioCurve;

    public function new() {}

}
