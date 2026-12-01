package ceramic;

import ceramic.Shortcuts.*;

/**
 * Base class for audio filters that can process audio buffers in real-time.
 * 
 * AudioFilter is an abstract class for creating custom audio effects that can be
 * attached to audio buses for real-time processing. Filters process audio data
 * as it flows through the bus, allowing effects like reverb, distortion, EQ, etc.
 * 
 * To create a custom filter:
 * 1. Extend this class
 * 2. Mark parameters with `@param` metadata
 * 3. Implement the `workletClass()` method
 * 4. Create a corresponding AudioFilterWorklet class
 * 
 * The macro system automatically generates getters/setters for `@param` fields
 * and handles thread-safe parameter updates.
 * 
 * ```haxe
 * class MyFilter extends AudioFilter {
 *     @param public var frequency:Float = 1000;
 *     @param public var resonance:Float = 1;
 *     
 *     override function workletClass():Class<AudioFilterWorklet> {
 *         return MyFilterWorklet;
 *     }
 * }
 * 
 * // Use the filter
 * var filter = new MyFilter();
 * audio.master.addFilter(filter); // Add to the master bus
 * ```
 * 
 * @see AudioFilterWorklet
 * @see LowPassFilter
 * @see HighPassFilter
 */
#if !macro
@:autoBuild(ceramic.macros.AudioFiltersMacro.buildFilter())
#end
abstract class AudioFilter extends Entity {

    /**
     * Fired when the audio filter is successfully attached to a given bus.
     * When this event is emitted, the filter is fully initialized and processing audio.
     * The underlying audio worklet has been created and connected to the audio graph.
     * @param bus The bus this filter is now attached to
     */
    @event function ready(bus:AudioBus):Void;

    static var _nextFilterId:Int = 1;

    /**
     * The unique identifier for this filter instance.
     * Automatically assigned on creation.
     */
    public final filterId:Int;

    /**
     * The bus this filter is currently attached to.
     * `null` means the filter is not attached to any bus.
     * Read-only - use `AudioBus.addFilter()` / `removeFilter()` to change.
     */
    public var bus(default, null):AudioBus = null;

    /**
     * The number of the bus this filter is on, for the backend. -1 when it
     * is not on a bus.
     */
    var busIndex:Int = -1;

    /**
     * Whether this filter is currently processing audio.
     * Set to false to bypass the filter while keeping it attached.
     */
    public var active:Bool = true;

    // When worklets run through the haxe runtime on the audio thread
    // (native, without the standalone audio worklets library), that thread
    // copies `params` itself and these locks keep it away from a batch of
    // changes being written. When the worklets are compiled on their own
    // (the standalone library of native targets, Burst C# on Unity),
    // `params` is only used by the main thread, which hands a copy over:
    // no lock is needed.
    #if (sys && !ceramic_standalone_audio_worklets)
    private final paramsLock = new ceramic.SpinLock();
    private final paramsAcquireLock = new ceramic.SpinLock();
    #end

    private final params:Array<Float> = [];

    private var paramsChanged:Bool = false;

    private var paramsAcquired:Bool = false;

    /**
     * Get a boolean parameter at the given position.
     * Used internally by generated property getters.
     * @param index Parameter index (0-based)
     * @return Boolean value (false if null)
     */
    private function getBool(index:Int):Bool {
        final val:Null<Float> = params[index];
        return val != null ? val != 0 : false;
    }

    /**
     * Get an integer parameter at the given position.
     * Used internally by generated property getters.
     * @param index Parameter index (0-based)
     * @return Integer value (0 if null)
     */
    private function getInt(index:Int):Int {
        final val:Null<Float> = params[index];
        return val != null ? Std.int(val) : 0;
    }

    /**
     * Get a float parameter at the given position.
     * Used internally by generated property getters.
     * @param index Parameter index (0-based)
     * @return Float value (0.0 if null)
     */
    private function getFloat(index:Int):Float {
        final val:Null<Float> = params[index];
        return val != null ? val : 0;
    }

    private function setBool(index:Int, value:Bool):Void {
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.acquire();
        #end
        var selfAcquireParams = !paramsAcquired;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.release();
        #end
        if (selfAcquireParams) {
            acquireParams();
        }
        final prevValue = params[index];
        final newValue = value ? 1.0 : 0.0;
        params[index] = newValue;
        if (newValue != prevValue) {
            paramsChanged = true;
        }
        if (selfAcquireParams) {
            releaseParams();
        }
    }

    private function setInt(index:Int, value:Int):Void {
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.acquire();
        #end
        var selfAcquireParams = !paramsAcquired;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.release();
        #end
        if (selfAcquireParams) {
            acquireParams();
        }
        final prevValue = params[index];
        final newValue = value;
        params[index] = newValue;
        if (newValue != prevValue) {
            paramsChanged = true;
        }
        if (selfAcquireParams) {
            releaseParams();
        }
    }

    private function setFloat(index:Int, value:Float):Void {
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.acquire();
        #end
        var selfAcquireParams = !paramsAcquired;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.release();
        #end
        if (selfAcquireParams) {
            acquireParams();
        }
        final prevValue = params[index];
        final newValue = value;
        params[index] = newValue;
        if (newValue != prevValue) {
            paramsChanged = true;
        }
        if (selfAcquireParams) {
            releaseParams();
        }
    }

    /**
     * Starts a batch of param changes: the changes made until
     * `releaseParams()` reach the worklet together, a processed block
     * never sees only some of them.
     *
     * To call from the main thread, and not twice without a
     * `releaseParams()` in between. Keep a batch short: on some targets
     * the audio thread waits for its end.
     */
    public function acquireParams():Void {
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsLock.acquire();
        paramsAcquireLock.acquire();
        #end
        paramsChanged = false;
        paramsAcquired = true;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.release();
        #end
    }

    #if (sys && !ceramic_standalone_audio_worklets)

    /**
     * Audio thread: takes the lock of the params to copy them, unless a
     * change or a batch of changes is being written, in which case it
     * returns `false` at once. The audio thread never waits for the main
     * thread here, and it does not touch what `acquireParams()` and
     * `releaseParams()` keep track of, which stays to the main thread.
     */
    @:allow(backend.Audio)
    inline function tryLockParamsForCopy():Bool {
        return paramsLock.tryAcquire();
    }

    /**
     * Audio thread: releases what `tryLockParamsForCopy()` took.
     */
    @:allow(backend.Audio)
    inline function unlockParamsAfterCopy():Void {
        paramsLock.release();
    }

    #end

    /**
     * Releases the params previously acquired with `acquireParams()`.
     * @param notifyChanges When `false`, params that changed during the
     *        acquisition are not notified to the audio backend: the caller
     *        takes responsibility for handling them. Used when copying
     *        params to the worklet, as the notification would try to acquire
     *        locks that are already held at that point.
     * @return Whether params changed during the acquisition
     */
    public function releaseParams(notifyChanges:Bool = true):Bool {
        var paramsDidChange = paramsChanged;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.acquire();
        #end
        paramsChanged = false;
        paramsAcquired = false;
        #if (sys && !ceramic_standalone_audio_worklets)
        paramsAcquireLock.release();
        paramsLock.release();
        #end
        if (paramsDidChange && notifyChanges && busIndex >= 0 && audio.ready) {
            app.backend.audio.filterParamsChanged(busIndex, filterId);
        }
        return paramsDidChange;
    }

    public function new() {
        super();
        filterId = _nextFilterId++;
        _initDefaultParamValues();
    }

    @:noCompletion private function _initDefaultParamValues():Void {
        // Internal, handled by macro
    }

    /**
     * Called when filter is attached to a bus
     */
    @:allow(ceramic.AudioBus)
    function attach(bus:AudioBus):Void {
        this.bus = bus;
        this.busIndex = bus.index;
    }

    /**
     * Called when filter is detached from a bus
     */
    @:allow(ceramic.AudioBus)
    function detach(bus:AudioBus):Void {
        this.bus = null;
        this.busIndex = -1;
    }

    /**
     * The backend tells that this filter is processing the sound of its bus.
     */
    function backendReady(busIndex:Int):Void {
        // The filter may have been moved or removed in between
        if (bus != null && bus.index == busIndex) {
            emitReady(bus);
        }
    }

    /**
     * Return the AudioFilterWorklet class that implements the actual audio processing.
     * This method must be overridden by subclasses to specify their worklet implementation.
     * The worklet class handles the real-time audio processing on the audio thread.
     * @return The worklet class to instantiate for this filter
     */
    @:allow(ceramic.Audio)
    public abstract function workletClass():Class<AudioFilterWorklet>;

    /**
     * Return the number of parameters this filter has.
     * This is automatically generated by the macro system based on `@param` fields.
     * Subclasses should not override this method.
     * @return Number of parameters
     */
    public function numParams():Int {
        return 0;
    }

    /**
     * The names of the parameters of this filter, in the order of their
     * index. Generated from the `@param` fields of the worklet.
     */
    public function paramNames():Array<String> {
        return [];
    }

    /**
     * The type of each parameter, in the same order as `paramNames()`:
     * `Float`, `Int` or `Bool`.
     */
    public function paramKinds():Array<String> {
        return [];
    }

    /**
     * Gets the index of a parameter from its name.
     * @return The index, or `-1` if the filter has no such parameter
     */
    public function paramIndex(name:String):Int {
        final names = paramNames();
        for (i in 0...names.length) {
            if (names[i] == name) return i;
        }
        return -1;
    }

    /**
     * Gets the value of a parameter from its name, as a number: a boolean
     * parameter gives `1` or `0`.
     * @return The value, or `0` if the filter has no such parameter
     */
    public function getParam(name:String):Float {
        final index = paramIndex(name);
        return index == -1 ? 0 : getFloat(index);
    }

    /**
     * Sets the value of a parameter from its name, as a number: a boolean
     * parameter is `true` for any value that is not `0`, an integer one
     * takes the rounded value. Same as setting the typed field of the
     * filter, for what only knows the name (a mixer file, a tool).
     * @return `false` if the filter has no such parameter
     */
    public function setParam(name:String, value:Float):Bool {
        final index = paramIndex(name);
        if (index == -1) return false;
        switch paramKinds()[index] {
            case 'Bool': setBool(index, value != 0);
            case 'Int': setInt(index, Math.round(value));
            default: setFloat(index, value);
        }
        return true;
    }

    override function destroy() {
        if (bus != null) {
            bus.removeFilter(this);
        }
        super.destroy();
    }

}
