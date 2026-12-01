package backend;

import unityengine.MonoBehaviour;

#if !no_backend_docs
/**
 * Unity MonoBehaviour component of the master bus.
 *
 * It lives next to the AudioListener, where it gets the final mix: every
 * audio source and every bus, after the audio mixer. What is heard goes
 * through the filters of the master bus, then through its volume.
 *
 * @see backend.AudioSources Adds this component to the audio listener
 */
#end
@:native('CeramicAudioMaster')
extern class CeramicAudioMaster extends MonoBehaviour {

    #if !no_backend_docs
    /**
     * Volume applied to everything that is heard, after the filters of
     * the master bus.
     */
    #end
    var outputVolume:Single;

}
