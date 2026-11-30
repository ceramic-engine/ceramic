package backend;

import ceramic.AudioFilterWorklet;

/**
 * Standalone audio worklet host (pure C++ context, transpiled by
 * reflaxe.CPP: no hxcpp, no GC).
 *
 * This is the haxe side of the `audio_worklets` library. It only creates
 * worklet instances, through a generated factory (a plain switch of
 * constructor calls emitted in the generated `Main.hx`), because
 * reflection is not available in this context.
 *
 * Everything else lives in the C++ glue (`audio_worklets.cpp`): the list
 * of worklets of each bus, the hand over of their params to the audio
 * thread, and the calls to `process`. The transpiled haxe code copies
 * reference counted handles and grows containers where the source does
 * not show it, which is what the audio thread must not do; the glue
 * states every access explicitly.
 *
 * `createWorklet` is called from the control (main) thread only.
 */
class Audio {

    static var _factory:Null<(className:String, filterId:Int, bus:Int)->Null<AudioFilterWorklet>> = null;

    /**
     * Registers the generated worklet factory. Called by the generated
     * `main()`, which the embedding code must run once at startup
     * (the C glue does it in `audio_worklets_init()`).
     */
    public static function init(factory:(className:String, filterId:Int, bus:Int)->Null<AudioFilterWorklet>):Void {

        _factory = factory;

    }

    /**
     * Creates a worklet for the given class name.
     * @return The worklet, or `null` if the class name was not resolved by the factory
     */
    public static function createWorklet(className:String, filterId:Int, bus:Int):Null<AudioFilterWorklet> {

        if (_factory == null) return null;
        return _factory(className, filterId, bus);

    }

}
