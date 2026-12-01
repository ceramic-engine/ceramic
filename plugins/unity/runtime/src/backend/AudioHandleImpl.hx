package backend;

#if !no_backend_docs
/**
 * Unity-specific implementation of an audio playback handle: one sound that
 * is playing or paused in the audio engine.
 *
 * The values set on it are kept here, so that they can be read back at once
 * whatever the audio thread is doing, and sent to the engine.
 *
 * @see backend.Audio The main audio backend that creates handles
 * @see CeramicAudioApi The audio engine
 */
#end
class AudioHandleImpl {

    #if !no_backend_docs
    /** The handle of the voice in the audio engine, -1 when it has none */
    #end
    public var id:Int = -1;

    public var volume:Float = 0.5;

    public var pan:Float = 0;

    public var pitch:Float = 1;

    public var loop:Bool = false;

    public var bus:Int = 0;

    public var paused:Bool = false;

    #if !no_backend_docs
    /** `true` once the sound was stopped or reached its end */
    #end
    public var stopped:Bool = false;

    #if !no_backend_docs
    /** The audio resource being played */
    #end
    public var resource:AudioResourceImpl = null;

    #if !no_backend_docs
    /** The position last read from the engine, in seconds */
    #end
    public var position:Float = 0;

    public function new(resource:AudioResourceImpl, bus:Int) {

        this.resource = resource;
        this.bus = bus;

    }

}
