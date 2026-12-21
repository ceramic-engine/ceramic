package ceramic;

import ceramic.Shortcuts.*;

/**
 * A sound event of a bank: what the code plays by its name.
 *
 * An event says which sounds can be heard, on which bus, at which level, and
 * how it behaves when it is played often: one of several sounds picked each
 * time, a volume and a pitch that vary a little, a limit on how many of it
 * play at once, a minimum time between two of them. The code only knows the
 * name, so all of this can change without touching it.
 *
 * Events come from the `.audio` files of a project (see `AudioBank`):
 *
 * ```haxe
 * assets.add(Banks.PLAYER);
 * assets.onceComplete(this, success -> {
 *     var steps = audio.play(Banks.PLAYER.FOOTSTEP);
 * });
 * ```
 *
 * An event can also be found from names known at run time only:
 *
 * ```haxe
 * var event = audio.event('player', 'footstep');
 * if (event != null) event.play();
 * ```
 *
 * @see AudioBank
 * @see AudioEventInstance
 */
class AudioEvent {

    /**
     * Gives the random numbers (from 0 included to 1 excluded) used to pick
     * a sound and to vary volume, pitch and start offset. Replace it to get
     * the same choices on every run.
     */
    public static var random:()->Float = Math.random;

    /**
     * The name of the event, unique in its bank.
     */
    public var name(default, null):String;

    /**
     * The bank this event belongs to.
     */
    public var bank(default, null):AudioBank;

    /**
     * The id of this event: the name of its bank and its own name.
     */
    public var id(get, never):AudioEventId;
    inline function get_id():AudioEventId {
        return new AudioEventId(bank != null ? bank.name : '', name);
    }

    /**
     * The name of the bus the event plays on. `null` is the master bus. A
     * bus that does not exist yet is created when the event is played.
     */
    public var bus:String = null;

    /**
     * Volume of the event (0.0 is silence, 1.0 full volume). The default is
     * the one of a `Sound`.
     */
    public var volume:Float = 0.5;

    /**
     * Pitch of the event: 1.0 is the normal speed, 2.0 twice as fast and an
     * octave higher.
     */
    public var pitch:Float = 1;

    /**
     * Pan of the event: -1.0 is left, 0.0 center, 1.0 right.
     */
    public var pan:Float = 0;

    /**
     * Whether the sound starts over when it reaches its end.
     */
    public var loop:Bool = false;

    /**
     * Time between `play()` and the start of the sound, in seconds.
     */
    public var delay:Float = 0;

    /**
     * Duration of the fade the sound starts with, in seconds.
     */
    public var fadeIn:Float = 0;

    /**
     * Duration of the fade `stop()` ends the sound with, in seconds.
     */
    public var fadeOut:Float = 0;

    /**
     * How many instances of this event can play at once. `0` is no limit.
     */
    public var maxInstances:Int = 0;

    /**
     * What happens when the event is played while `maxInstances` of it
     * are already playing.
     */
    public var whenFull:AudioEventWhenFull = OLDEST;

    /**
     * Minimum time between two plays of this event, in seconds. A play that
     * comes sooner is ignored.
     */
    public var cooldown:Float = 0;

    /**
     * When `audio.maxVoices` sounds are playing, an event can only start by
     * stopping one of a priority that is not higher than its own.
     */
    public var priority:Int = 0;

    /**
     * How the sound is chosen each time the event is played.
     */
    public var pick:AudioEventPick = RANDOM_NO_REPEAT;

    /**
     * With `RANDOM_NO_REPEAT`: how many of the sounds played last cannot be
     * picked again. Never more than the number of sounds minus one.
     */
    public var avoidLast:Int = 1;

    /**
     * Each play multiplies the volume by a random value between these two.
     */
    public var volumeMin:Float = 1;

    public var volumeMax:Float = 1;

    /**
     * Each play multiplies the pitch by a random value between these two.
     */
    public var pitchMin:Float = 1;

    public var pitchMax:Float = 1;

    /**
     * Each play starts the sound at a random position between these two,
     * in seconds.
     */
    public var startOffsetMin:Float = 0;

    public var startOffsetMax:Float = 0;

    /**
     * The sounds this event can play.
     */
    public var sounds:Array<AudioEventSound> = [];

    /**
     * The layers of this event: sounds that play together on the same
     * timeline. When there is none, `sounds` is all the event plays.
     */
    public var layers:Array<AudioEventLayer> = [];

    /**
     * Start of the part of the sound the event loops on, in seconds, when
     * `loop` is `true` and the event has no section.
     */
    public var loopStart:Float = 0;

    /**
     * End of the part of the sound the event loops on, in seconds. `0` is
     * the end of the sound. What comes after it in the sound is only heard
     * once the instance is told to `finish()`.
     */
    public var loopEnd:Float = 0;

    /**
     * Tempo of the event, in beats per minute. `0` when it has none. It
     * gives the beats and the bars transitions can wait for, and the
     * `beat` event of an instance.
     */
    public var tempo:Float = 0;

    /**
     * How many beats a bar has.
     */
    public var beatsPerBar:Int = 4;

    /**
     * The sections of the timeline, sorted by their start.
     */
    public var sections:Array<AudioEventSection> = [];

    /**
     * When the event goes from a section to another one. The first one
     * that matches is used. Without a match the change is immediate.
     */
    public var transitions:Array<AudioEventTransition> = [];

    /**
     * The name of the section `finish()` goes to, the ending of a music
     * for instance. `null` when `finish()` only leaves the loop and lets
     * the sound play on to its end.
     */
    public var finishTo:String = null;

    /**
     * Whether the event has a timeline: layers, sections, a tempo or a
     * part it loops on.
     */
    public var hasTimeline(get, never):Bool;
    function get_hasTimeline():Bool {
        return layers.length > 0 || sections.length > 0 || tempo > 0 || loopStart > 0 || loopEnd > 0;
    }

    /**
     * Gets the index of a section from its name.
     * @return The index in `sections`, or `-1`
     */
    public function sectionIndex(name:String):Int {

        for (i in 0...sections.length) {
            if (sections[i].name == name) return i;
        }
        return -1;

    }

    /**
     * The parameters of this event: each instance has its own value of
     * them, set with `instance.set()`.
     */
    public var params:Array<AudioParam> = [];

    /**
     * What the parameters do to the event.
     */
    public var curves:Array<AudioEventCurve> = [];

    /**
     * For an instance that follows a visual: how far the sound goes left and
     * right with the place of the visual on screen, from 0 (not at all) to 1
     * (fully left or right at the edge of the screen). It adds to `pan`.
     */
    public var spread:Float = 1;

    /**
     * For an instance that follows a visual: the distance to the listener,
     * in screen units, under which it is heard at full volume.
     */
    public var fullVolumeDistance:Float = 0;

    /**
     * For an instance that follows a visual: the distance to the listener
     * from which it is not heard anymore. `0` when distance does not change
     * the volume.
     */
    public var silentDistance:Float = 0;

    /**
     * How the volume goes down between the two distances: from 0 (at
     * `fullVolumeDistance`) to 1 (at `silentDistance`), gives the volume.
     * A straight line when `null`.
     */
    public var falloff:AudioCurve = null;

    /**
     * The instances of this event that are playing, paused or waiting for
     * their delay, the oldest first.
     */
    public var instances(get, never):ReadOnlyArray<AudioEventInstance>;
    inline function get_instances():ReadOnlyArray<AudioEventInstance> {
        return _instances;
    }

    @:allow(ceramic.AudioEventInstance)
    var _instances:Array<AudioEventInstance> = [];

    /** `Timer.now` when the event was played last, or a negative value */
    var lastPlayTime:Float = -1;

    /** Indexes of the sounds played last, the most recent at the end */
    var history:Array<Int> = [];

    /** With `SHUFFLE`: indexes that are still to play in this round */
    var bag:Array<Int> = [];

    /** With `SEQUENCE`: index of the next sound */
    var nextIndex:Int = 0;

    public function new(name:String, ?bank:AudioBank) {

        this.name = name;
        this.bank = bank;

    }

    /**
     * Plays the event.
     * @return The instance that plays. When nothing can play (the event was
     *         played too soon after the last time, too many instances play
     *         already, its sound is not loaded), the instance is over
     *         already: its `state` is `STOPPED` and it is destroyed.
     */
    public function play():AudioEventInstance {

        final picked:Array<Sound> = canPlay() ? pickSounds() : null;

        if (picked == null) {
            return new AudioEventInstance(this, null, 1, 1, 0);
        }

        lastPlayTime = Timer.now;

        final volumeFactor = volumeMin + (volumeMax - volumeMin) * random();
        final pitchFactor = pitchMin + (pitchMax - pitchMin) * random();
        final startOffset = startOffsetMin + (startOffsetMax - startOffsetMin) * random();

        return new AudioEventInstance(this, picked, volumeFactor, pitchFactor, startOffset);

    }

    /**
     * Picks what an instance plays: one sound, or one sound for each layer.
     * @return The sounds, or `null` when one of them is not loaded
     */
    function pickSounds():Null<Array<Sound>> {

        final result:Array<Sound> = [];
        if (bank == null) return null;

        if (layers.length == 0) {
            final index = pickIndex();
            if (index == -1) return null;
            final sound = bank.sound(sounds[index].sound);
            if (sound == null) {
                log.warning('Audio event ${bank.name}/$name: sound ${sounds[index].sound} is not loaded');
                return null;
            }
            result.push(sound);
            return result;
        }

        for (i in 0...layers.length) {
            final list = layers[i].sounds;
            if (list.length == 0) {
                log.warning('Audio event ${bank.name}/$name: layer ${layers[i].name} has no sound');
                return null;
            }
            var total = 0.0;
            for (j in 0...list.length) total += list[j].weight > 0 ? list[j].weight : 0;
            var index = 0;
            if (list.length > 1 && total > 0) {
                var value = random() * total;
                for (j in 0...list.length) {
                    index = j;
                    value -= list[j].weight > 0 ? list[j].weight : 0;
                    if (value < 0) break;
                }
            }
            final sound = bank.sound(list[index].sound);
            if (sound == null) {
                log.warning('Audio event ${bank.name}/$name: sound ${list[index].sound} is not loaded');
                return null;
            }
            result.push(sound);
        }

        return result;

    }

    /**
     * Stops every instance of this event.
     * @param fadeOut Duration of the fade, in seconds. The `fadeOut` of the
     *                event when not given.
     */
    public function stopAll(?fadeOut:Float):Void {

        var i = _instances.length - 1;
        while (i >= 0) {
            if (i < _instances.length) _instances[i].stop(fadeOut);
            i--;
        }

    }

    /**
     * Tells whether a new instance can start now, and makes room for it
     * when the event or the engine is full.
     */
    function canPlay():Bool {

        if (sounds.length == 0 && layers.length == 0) return false;

        if (cooldown > 0 && lastPlayTime >= 0 && Timer.now - lastPlayTime < cooldown) {
            return false;
        }

        if (maxInstances > 0) {
            // Instances that are fading out to their end do not count
            var count = 0;
            for (i in 0..._instances.length) {
                if (!_instances[i].stopping) count++;
            }
            if (count >= maxInstances) {
                var victim:AudioEventInstance = null;
                switch whenFull {
                    case REFUSE:
                        return false;
                    case QUIETEST:
                        for (i in 0..._instances.length) {
                            final instance = _instances[i];
                            if (instance.stopping) continue;
                            if (victim == null || instance.effectiveVolume() < victim.effectiveVolume()) victim = instance;
                        }
                    default:
                        for (i in 0..._instances.length) {
                            if (!_instances[i].stopping) {
                                victim = _instances[i];
                                break;
                            }
                        }
                }
                if (victim != null) victim.stop(0);
            }
        }

        return @:privateAccess audio.makeRoomForVoice(priority);

    }

    function pickIndex():Int {

        final count = sounds.length;
        if (count == 0) return -1;
        if (count == 1) return 0;

        var index = 0;

        switch pick {

            case SEQUENCE:
                if (nextIndex >= count) nextIndex = 0;
                index = nextIndex;
                nextIndex = (nextIndex + 1) % count;

            case SHUFFLE:
                if (bag.length == 0) {
                    for (i in 0...count) bag.push(i);
                    // Fisher-Yates
                    var i = count - 1;
                    while (i > 0) {
                        final j = Std.int(random() * (i + 1));
                        final swap = bag[i];
                        bag[i] = bag[j];
                        bag[j] = swap;
                        i--;
                    }
                    // The round that starts must not open with the sound the last one ended with
                    final last = history.length > 0 ? history[history.length - 1] : -1;
                    if (bag[bag.length - 1] == last) {
                        final swap = bag[0];
                        bag[0] = bag[bag.length - 1];
                        bag[bag.length - 1] = swap;
                    }
                }
                index = bag.pop();
                if (index >= count) index = 0;

            case RANDOM:
                index = pickWeighted(0);

            default:
                var avoid = avoidLast;
                if (avoid > count - 1) avoid = count - 1;
                if (avoid < 0) avoid = 0;
                index = pickWeighted(avoid);
        }

        history.push(index);
        while (history.length > count) history.shift();

        return index;

    }

    /**
     * Picks a sound by weight, leaving out the `avoid` ones played last
     */
    function pickWeighted(avoid:Int):Int {

        final count = sounds.length;
        var total = 0.0;
        for (i in 0...count) {
            if (!wasPlayedLast(i, avoid)) total += weightOf(i);
        }

        if (total <= 0) {
            // Nothing left to pick with a weight: any of the allowed ones
            for (i in 0...count) {
                if (!wasPlayedLast(i, avoid)) return i;
            }
            return 0;
        }

        var value = random() * total;
        var result = -1;
        for (i in 0...count) {
            if (wasPlayedLast(i, avoid)) continue;
            result = i;
            value -= weightOf(i);
            if (value < 0) break;
        }

        return result == -1 ? 0 : result;

    }

    inline function weightOf(index:Int):Float {

        final weight = sounds[index].weight;
        return weight > 0 ? weight : 0;

    }

    function wasPlayedLast(index:Int, avoid:Int):Bool {

        var i = history.length - 1;
        var seen = 0;
        while (i >= 0 && seen < avoid) {
            if (history[i] == index) return true;
            i--;
            seen++;
        }
        return false;

    }

    /**
     * Reads the settings of the event from the data of a `.audio` file.
     * What the data does not give gets its default value. Instances that
     * are playing take the new volume, pitch and pan.
     */
    public function apply(data:Dynamic):Void {

        bus = stringOf(data, 'bus', null);
        volume = floatOf(data, 'volume', 0.5);
        pitch = floatOf(data, 'pitch', 1);
        pan = floatOf(data, 'pan', 0);
        loop = Reflect.field(data, 'loop') == true;
        delay = floatOf(data, 'delay', 0);
        fadeIn = floatOf(data, 'fadeIn', 0);
        fadeOut = floatOf(data, 'fadeOut', 0);
        maxInstances = Std.int(floatOf(data, 'maxInstances', 0));
        whenFull = switch stringOf(data, 'whenFull', null) {
            case 'quietest': QUIETEST;
            case 'refuse': REFUSE;
            default: OLDEST;
        };
        cooldown = floatOf(data, 'cooldown', 0);
        priority = Std.int(floatOf(data, 'priority', 0));
        pick = switch stringOf(data, 'pick', null) {
            case 'random': RANDOM;
            case 'shuffle': SHUFFLE;
            case 'sequence': SEQUENCE;
            default: RANDOM_NO_REPEAT;
        };
        avoidLast = Std.int(floatOf(data, 'avoidLast', 1));

        volumeMin = rangeOf(data, 'volumeRange', 0, 1);
        volumeMax = rangeOf(data, 'volumeRange', 1, 1);
        pitchMin = rangeOf(data, 'pitchRange', 0, 1);
        pitchMax = rangeOf(data, 'pitchRange', 1, 1);
        startOffsetMin = rangeOf(data, 'startOffset', 0, 0);
        startOffsetMax = rangeOf(data, 'startOffset', 1, 0);

        final newSounds = soundsOf(Reflect.field(data, 'sounds'));

        loopStart = floatOf(data, 'loopStart', 0);
        loopEnd = floatOf(data, 'loopEnd', 0);
        tempo = floatOf(data, 'tempo', 0);
        beatsPerBar = Std.int(floatOf(data, 'beatsPerBar', 4));
        if (beatsPerBar < 1) beatsPerBar = 1;
        finishTo = stringOf(data, 'finishTo', null);

        final newLayers:Array<AudioEventLayer> = [];
        final rawLayers:Dynamic = Reflect.field(data, 'layers');
        if (rawLayers != null && Std.isOfType(rawLayers, Array)) {
            final list:Array<Dynamic> = rawLayers;
            for (i in 0...list.length) {
                final item:Dynamic = list[i];
                if (item == null) continue;
                final layer = new AudioEventLayer(stringOf(item, 'name', 'layer' + (i + 1)));
                layer.volume = floatOf(item, 'volume', 1);
                layer.sounds = soundsOf(Reflect.field(item, 'sounds'));
                layer.curves = curvesOf(Reflect.field(item, 'curves'), false);
                newLayers.push(layer);
            }
        }
        layers = newLayers;

        final newSections:Array<AudioEventSection> = [];
        final rawSections:Dynamic = Reflect.field(data, 'sections');
        if (rawSections != null && Std.isOfType(rawSections, Array)) {
            final list:Array<Dynamic> = rawSections;
            for (i in 0...list.length) {
                final item:Dynamic = list[i];
                final sectionName = stringOf(item, 'name', null);
                if (sectionName == null) continue;
                final section = new AudioEventSection(sectionName, floatOf(item, 'start', 0), Reflect.field(item, 'loop') == true);
                section.then = stringOf(item, 'then', null);
                // Kept sorted by start
                var at = newSections.length;
                while (at > 0 && newSections[at - 1].start > section.start) at--;
                newSections.insert(at, section);
            }
        }
        sections = newSections;

        final newTransitions:Array<AudioEventTransition> = [];
        final rawTransitions:Dynamic = Reflect.field(data, 'transitions');
        if (rawTransitions != null && Std.isOfType(rawTransitions, Array)) {
            final list:Array<Dynamic> = rawTransitions;
            for (i in 0...list.length) {
                final item:Dynamic = list[i];
                if (item == null) continue;
                final transition = new AudioEventTransition();
                transition.from = stringOf(item, 'from', '*');
                transition.to = stringOf(item, 'to', '*');
                transition.when = switch stringOf(item, 'when', 'now') {
                    case 'beat': 'beat';
                    case 'bar': 'bar';
                    case 'end': 'end';
                    default: 'now';
                };
                transition.fade = floatOf(item, 'fade', 0);
                newTransitions.push(transition);
            }
        }
        transitions = newTransitions;

        final newParams:Array<AudioParam> = [];
        final rawParams:Dynamic = Reflect.field(data, 'params');
        if (rawParams != null && Std.isOfType(rawParams, Array)) {
            final list:Array<Dynamic> = rawParams;
            for (i in 0...list.length) {
                final paramName = stringOf(list[i], 'name', null);
                if (paramName == null) continue;
                final param = new AudioParam(paramName);
                param.apply(list[i], true);
                newParams.push(param);
            }
        }
        params = newParams;

        curves = curvesOf(Reflect.field(data, 'curves'), true);

        final position:Dynamic = Reflect.field(data, 'position');
        // (`pan` is the name it had in older files)
        spread = position != null ? floatOf(position, 'spread', floatOf(position, 'pan', 1)) : 1;
        fullVolumeDistance = position != null ? floatOf(position, 'full', 0) : 0;
        silentDistance = position != null ? floatOf(position, 'silent', 0) : 0;
        falloff = position != null ? AudioCurve.fromData(Reflect.field(position, 'falloff')) : null;

        // The memory of what was played refers to the sounds by their index
        var sameSounds = newSounds.length == sounds.length;
        if (sameSounds) {
            for (i in 0...sounds.length) {
                if (sounds[i].sound != newSounds[i].sound) {
                    sameSounds = false;
                    break;
                }
            }
        }
        sounds = newSounds;
        if (!sameSounds) {
            history = [];
            bag = [];
            nextIndex = 0;
        }

        for (i in 0..._instances.length) {
            @:privateAccess _instances[i].applyAll();
        }

    }

    static function soundsOf(rawSounds:Dynamic):Array<AudioEventSound> {

        final result:Array<AudioEventSound> = [];
        if (rawSounds != null && Std.isOfType(rawSounds, Array)) {
            final list:Array<Dynamic> = rawSounds;
            for (i in 0...list.length) {
                final item:Dynamic = list[i];
                if (item == null) continue;
                if (Std.isOfType(item, String)) {
                    result.push(new AudioEventSound(item));
                }
                else {
                    final soundName = stringOf(item, 'sound', null);
                    if (soundName != null) {
                        result.push(new AudioEventSound(soundName, floatOf(item, 'weight', 1)));
                    }
                }
            }
        }
        return result;

    }

    static function curvesOf(rawCurves:Dynamic, allowPitch:Bool):Array<AudioEventCurve> {

        final result:Array<AudioEventCurve> = [];
        if (rawCurves != null && Std.isOfType(rawCurves, Array)) {
            final list:Array<Dynamic> = rawCurves;
            for (i in 0...list.length) {
                final paramName = stringOf(list[i], 'param', null);
                final target = stringOf(list[i], 'target', 'volume');
                final curve = AudioCurve.fromData(list[i] != null ? Reflect.field(list[i], 'points') : null);
                if (paramName == null || curve == null) continue;
                if (target != 'volume' && target != 'pan' && !(allowPitch && target == 'pitch')) continue;
                result.push(new AudioEventCurve(paramName, target, curve));
            }
        }
        return result;

    }

    static function floatOf(data:Dynamic, field:String, fallback:Float):Float {

        if (data == null) return fallback;
        final value:Dynamic = Reflect.field(data, field);
        if (value == null) return fallback;
        if (Std.isOfType(value, Float) || Std.isOfType(value, Int)) {
            final result:Float = value;
            return Math.isNaN(result) ? fallback : result;
        }
        return fallback;

    }

    static function stringOf(data:Dynamic, field:String, fallback:String):String {

        if (data == null) return fallback;
        final value:Dynamic = Reflect.field(data, field);
        if (value == null || !Std.isOfType(value, String)) return fallback;
        final result:String = value;
        return result.length == 0 ? fallback : result;

    }

    static function rangeOf(data:Dynamic, field:String, index:Int, fallback:Float):Float {

        final value:Dynamic = Reflect.field(data, field);
        if (value == null || !Std.isOfType(value, Array)) return fallback;
        final list:Array<Dynamic> = value;
        if (index >= list.length) return list.length > 0 ? floatOfValue(list[list.length - 1], fallback) : fallback;
        return floatOfValue(list[index], fallback);

    }

    static function floatOfValue(value:Dynamic, fallback:Float):Float {

        if (value == null) return fallback;
        if (Std.isOfType(value, Float) || Std.isOfType(value, Int)) {
            final result:Float = value;
            return Math.isNaN(result) ? fallback : result;
        }
        return fallback;

    }

}
