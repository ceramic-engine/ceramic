package ceramic;

/**
 * A named state of the audio mixer: a set of bus volumes, mutes, pans,
 * pitches and filter settings the code applies and releases.
 *
 * "paused" lowers the music and muffles it, "underwater" filters everything
 * but the interface. A snapshot only holds what it changes, so several of
 * them can be applied at once, in any order: they are blended in the order
 * of the mixer file.
 *
 * ```haxe
 * var paused = audio.snapshot(Snapshots.PAUSED);
 * paused.apply();       // over the blend in time set in the mixer
 * paused.release(0.1);  // or over a time given here
 * ```
 *
 * @see AudioMixer
 */
class AudioSnapshot {

    /**
     * The name of the snapshot.
     */
    public var name(default, null):String;

    /**
     * The time it takes to be fully applied, in seconds, when `apply()` is
     * not given one.
     */
    public var fadeIn:Float = 0;

    /**
     * The time it takes to be fully released, in seconds, when `release()`
     * is not given one.
     */
    public var fadeOut:Float = 0;

    /**
     * How much the snapshot is applied: 0 not at all, 1 fully.
     */
    public var weight(default, null):Float = 0;

    /**
     * `true` once the snapshot was applied and until it is released.
     */
    public var active(get, never):Bool;
    inline function get_active():Bool {
        return target > 0;
    }

    var target:Float = 0;

    /** How much the weight changes in one second, on its way to its target */
    var rate:Float = 0;

    @:allow(ceramic.AudioMixer)
    var buses:Array<AudioSnapshotBus> = [];

    /** The mixer this snapshot belongs to */
    @:allow(ceramic.AudioMixer)
    var mixer:AudioMixer = null;

    @:allow(ceramic.AudioMixer)
    function new(name:String) {

        this.name = name;

    }

    /**
     * Applies the snapshot. Does nothing more if it is applied already.
     * @param fade The time it takes, in seconds. `fadeIn` when not given.
     */
    public function apply(?fade:Float):Void {

        moveTo(1, fade != null ? fade : fadeIn);

    }

    /**
     * Releases the snapshot: what it changed goes back to what the mixer
     * and the other snapshots say.
     * @param fade The time it takes, in seconds. `fadeOut` when not given.
     */
    public function release(?fade:Float):Void {

        moveTo(0, fade != null ? fade : fadeOut);

    }

    function moveTo(target:Float, duration:Float):Void {

        this.target = target;
        if (duration <= 0) {
            weight = target;
            rate = 0;
            // Without a fade, the change is heard without waiting for the next frame
            if (mixer != null && !mixer.destroyed) @:privateAccess mixer.update(0);
        }
        else {
            rate = 1 / duration;
        }

    }

    @:allow(ceramic.AudioMixer)
    function update(delta:Float):Void {

        if (weight == target) return;

        if (rate <= 0) {
            weight = target;
            return;
        }

        if (weight < target) {
            weight += rate * delta;
            if (weight > target) weight = target;
        }
        else {
            weight -= rate * delta;
            if (weight < target) weight = target;
        }

    }

    @:allow(ceramic.AudioMixer)
    function busOf(name:String):Null<AudioSnapshotBus> {

        for (i in 0...buses.length) {
            if (buses[i].bus == name) return buses[i];
        }
        return null;

    }

}

/**
 * What a snapshot changes on one bus. A value that is `null` is left alone.
 */
@:allow(ceramic.AudioMixer)
@:allow(ceramic.AudioSnapshot)
class AudioSnapshotBus {

    public var bus:String;

    public var volume:Null<Float> = null;

    public var pan:Null<Float> = null;

    public var pitch:Null<Float> = null;

    public var mute:Null<Bool> = null;

    /** Filter settings, as the id of the filter, the name of the param and its value */
    public var filterIds:Array<String> = [];

    public var filterParams:Array<String> = [];

    public var filterValues:Array<Float> = [];

    public function new(bus:String) {

        this.bus = bus;

    }

}
