package ceramic;

import ceramic.Shortcuts.*;
import tracker.Observable;

/**
 * A bank of audio events: the content of a `.audio` file.
 *
 * A bank is what gets loaded and unloaded: loading it loads the sounds its
 * events need, destroying it frees them. Its events are played by their
 * name, from the constants generated for the project or from strings:
 *
 * ```haxe
 * assets.add(Banks.PLAYER);
 * assets.onceComplete(this, success -> {
 *     audio.play(Banks.PLAYER.FOOTSTEP);
 *
 *     // Same thing, with names known at run time only
 *     audio.event('player', 'footstep').play();
 * });
 * ```
 *
 * @see AudioBankAsset
 * @see AudioEvent
 */
class AudioBank extends Entity implements Observable {

    /**
     * The name of the bank, which is the name of its asset.
     */
    public var name(default, null):String;

    /**
     * The asset this bank was loaded from, if any.
     */
    public var asset:AudioBankAsset = null;

    /**
     * Goes up by one each time the content of the bank changes: when its
     * file is loaded again after a change on disk, for instance.
     */
    @observe public var revision:Int = 0;

    /**
     * The events of the bank, in the order of its file.
     */
    public var events(get, never):ReadOnlyArray<AudioEvent>;
    inline function get_events():ReadOnlyArray<AudioEvent> {
        return _events;
    }

    var _events:Array<AudioEvent> = [];

    var eventsByName:Map<String, AudioEvent> = new Map();

    /**
     * Where the sounds of the bank are looked for. Set by the asset of the
     * bank. For a bank made by hand, give the assets the sounds are in.
     */
    public var assets:Assets = null;

    public function new(name:String) {

        super();

        this.name = name;

        @:privateAccess audio.bankCreated(this);

    }

    /**
     * Gets an event of this bank from its name.
     * @return The event, or `null` if the bank has none with that name
     */
    public function event(name:String):Null<AudioEvent> {

        return eventsByName.get(name);

    }

    /**
     * Gets a sound the events of this bank can play.
     * @param name The name of the sound asset
     * @return The sound, or `null` if it is not loaded
     */
    public function sound(name:String):Null<Sound> {

        if (assets == null) return null;
        return assets.sound(name);

    }

    /**
     * The names of the sound assets the events of this bank play, each one
     * once.
     */
    public function soundNames():Array<String> {

        final result:Array<String> = [];
        final used = new Map<String, Bool>();
        for (i in 0..._events.length) {
            final lists:Array<Array<AudioEventSound>> = [_events[i].sounds];
            for (layer in _events[i].layers) lists.push(layer.sounds);
            for (sounds in lists) {
                for (j in 0...sounds.length) {
                    final soundName = sounds[j].sound;
                    if (soundName != null && !used.exists(soundName)) {
                        used.set(soundName, true);
                        result.push(soundName);
                    }
                }
            }
        }
        return result;

    }

    /**
     * The names of the sound assets the data of a `.audio` file refers to,
     * each one once.
     */
    public static function soundNamesOfData(data:Dynamic):Array<String> {

        final result:Array<String> = [];
        final used = new Map<String, Bool>();
        final rawEvents:Dynamic = data != null ? Reflect.field(data, 'events') : null;
        if (rawEvents == null || !Std.isOfType(rawEvents, Array)) return result;
        final list:Array<Dynamic> = rawEvents;
        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            if (item == null) continue;
            // The sounds of the event, and those of its layers
            final holders:Array<Dynamic> = [item];
            final rawLayers:Dynamic = Reflect.field(item, 'layers');
            if (rawLayers != null && Std.isOfType(rawLayers, Array)) {
                final layers:Array<Dynamic> = rawLayers;
                for (layer in layers) {
                    if (layer != null) holders.push(layer);
                }
            }
            for (holder in holders) {
                final rawSounds:Dynamic = Reflect.field(holder, 'sounds');
                if (rawSounds == null || !Std.isOfType(rawSounds, Array)) continue;
                final sounds:Array<Dynamic> = rawSounds;
                for (j in 0...sounds.length) {
                    final entry:Dynamic = sounds[j];
                    if (entry == null) continue;
                    final rawName:Dynamic = Std.isOfType(entry, String) ? entry : Reflect.field(entry, 'sound');
                    if (rawName == null || !Std.isOfType(rawName, String)) continue;
                    final soundName:String = rawName;
                    if (soundName.length > 0 && !used.exists(soundName)) {
                        used.set(soundName, true);
                        result.push(soundName);
                    }
                }
            }
        }
        return result;

    }

    /**
     * Reads the events from the data of a `.audio` file:
     *
     * ```json
     * {
     *     "version": 1,
     *     "events": [
     *         { "name": "footstep", "bus": "sfx", "sounds": ["sounds/step_01", "sounds/step_02"] }
     *     ]
     * }
     * ```
     *
     * An event that exists already keeps its identity and takes the new
     * settings, so what holds it keeps working. An event that is not in the
     * data anymore is removed and its instances are stopped.
     */
    public function apply(data:Dynamic):Void {

        final rawEvents:Dynamic = data != null ? Reflect.field(data, 'events') : null;
        final list:Array<Dynamic> = rawEvents != null && Std.isOfType(rawEvents, Array) ? rawEvents : [];

        final newEvents:Array<AudioEvent> = [];
        final newByName = new Map<String, AudioEvent>();

        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            if (item == null) continue;
            final rawName:Dynamic = Reflect.field(item, 'name');
            if (rawName == null || !Std.isOfType(rawName, String)) {
                log.warning('Audio bank $name: an event without a name is ignored');
                continue;
            }
            final eventName:String = rawName;
            if (newByName.exists(eventName)) {
                log.warning('Audio bank $name: event $eventName is there twice, the second one is ignored');
                continue;
            }
            var event = eventsByName.get(eventName);
            if (event == null) {
                event = new AudioEvent(eventName, this);
            }
            event.apply(item);
            newEvents.push(event);
            newByName.set(eventName, event);
        }

        for (i in 0..._events.length) {
            final previous = _events[i];
            if (!newByName.exists(previous.name)) {
                previous.stopAll(0);
            }
        }

        _events = newEvents;
        eventsByName = newByName;
        revision++;

    }

    override function destroy() {

        for (i in 0..._events.length) {
            _events[i].stopAll(0);
        }

        @:privateAccess audio.bankDestroyed(this);

        super.destroy();

        if (asset != null) {
            final toDestroy = asset;
            asset = null;
            toDestroy.destroy();
        }

    }

}
