package backend;

#if (cpp && ceramic_standalone_audio_worklets)

/**
 * Bindings to the standalone `audio_worklets` library (plain C++
 * transpiled from the worklet haxe sources by reflaxe.CPP + a C ABI
 * glue), used when `ceramic_standalone_audio_worklets` is enabled.
 *
 * In that mode, audio worklet processing runs entirely outside of the
 * hxcpp runtime: the audio thread executes only plain C++ and is never
 * attached to hxcpp (no GC interaction, no GC pauses).
 *
 * All the functions below are called from the main thread; the audio
 * thread side is wired directly at the C++ level through the
 * `audio_worklets_clay_*` callbacks (see `AudioWorkletsCallbacks`).
 */
@:keep
@:include('audio_worklets.h')
@:build(backend.AudioWorkletsLinc.xml('audio_worklets', '../../../audio/'))
extern class AudioWorklets {

    /**
     * Initializes the library (runs the generated haxe main(), which
     * registers the generated worklet factory). Call once.
     */
    @:native('audio_worklets_init')
    static function init():Void;

    /**
     * Creates a worklet of the given class (fully qualified haxe class
     * name) and makes it process the given bus. `values` holds the `count`
     * first parameter values it starts with.
     * Returns 1 on success, 0 if the class name is unknown.
     */
    @:native('audio_worklets_add_bus_filter')
    static function addBusFilter(bus:Int, filterId:Int, workletClass:cpp.ConstCharStar, values:cpp.RawConstPointer<cpp.Float64>, count:Int):Int;

    /**
     * Removes the worklet associated with the given filter. It is freed
     * once the audio thread is past it.
     */
    @:native('audio_worklets_destroy_bus_filter')
    static function destroyBusFilter(bus:Int, filterId:Int):Void;

    /**
     * Updates the worklet parameter values of the given filter (values
     * are copied; the audio thread takes all the values of one call, or
     * none of them).
     */
    @:native('audio_worklets_set_params')
    static function setParams(bus:Int, filterId:Int, values:cpp.RawConstPointer<cpp.Float64>, count:Int):Void;

    /**
     * Returns 1 once the worklet of the given filter has processed a block.
     */
    @:native('audio_worklets_filter_ready')
    static function filterReady(bus:Int, filterId:Int):Int;

    /**
     * Frees what was removed while the audio thread was using it, if it
     * is past it now.
     */
    @:native('audio_worklets_collect')
    static function collect():Void;

    /**
     * Number of blocks processed on the given bus since the start.
     */
    @:native('audio_worklets_bus_blocks')
    static function busBlocks(bus:Int):cpp.UInt32;

    /**
     * The highest level that left the filters of a bus since this was last
     * called, before the volume of the bus.
     */
    @:native('audio_worklets_bus_peak')
    static function busPeak(bus:Int):cpp.Float32;

    /**
     * Number of worklets currently attached to a bus (statistics, for tests).
     */
    @:native('audio_worklets_live_worklets')
    static function liveWorklets():Int;

    /**
     * Number of removed worklets and worklet lists that are not freed yet
     * (statistics, for tests).
     */
    @:native('audio_worklets_pending_reclaim')
    static function pendingReclaim():Int;

    /**
     * Number of times, since the start, something removed could not be
     * freed at once because the audio thread was inside a block of its bus
     * (statistics, for tests).
     */
    @:native('audio_worklets_deferred_reclaims')
    static function deferredReclaims():cpp.UInt32;

    /**
     * Number of times, since the start, the audio thread left an update
     * of params for the next block because the main thread was writing it
     * (statistics, for tests).
     */
    @:native('audio_worklets_param_retries')
    static function paramRetries():cpp.UInt32;

    /**
     * Returns 1 while the audio engine has an active bus filter
     * instance on the given bus (see `audio_worklets_clay_create`).
     */
    @:native('audio_worklets_clay_bus_ready')
    static function clayBusReady(bus:Int):Int;

}

#end
