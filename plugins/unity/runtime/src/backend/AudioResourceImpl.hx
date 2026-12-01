package backend;

#if !no_backend_docs
/**
 * Unity-specific implementation of an audio resource.
 *
 * The samples of a sound are kept by the audio engine (see `CeramicAudioApi`),
 * decoded, in memory that the garbage collector does not manage. This object
 * only holds the id the engine gave them.
 *
 * Audio resources are cached and reference-counted by the Audio backend to
 * avoid loading the same audio file multiple times. The path is used as the
 * cache key to identify resources.
 *
 * @see backend.Audio Manages the lifecycle of audio resources
 * @see AudioHandleImpl Uses these resources for playback
 */
#end
class AudioResourceImpl {

    #if !no_backend_docs
    /**
     * The path or identifier for this audio resource.
     * Used as a cache key to avoid duplicate loading.
     * For file-based resources, this is the file path.
     * For generated resources, this is a unique identifier.
     */
    #end
    public var path:String;

    #if !no_backend_docs
    /**
     * The id of the samples of this sound in the audio engine.
     */
    #end
    public var soundId:Int;

    #if !no_backend_docs
    /**
     * Duration of the sound in seconds.
     */
    #end
    public var duration:Float;

    public function new(path:String, soundId:Int) {

        this.path = path;
        this.soundId = soundId;
        this.duration = CeramicAudioApi.SoundDuration(soundId);

    }

}
