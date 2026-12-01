// Host of the audio engine where scriptable audio generators do not exist
// (before Unity 6000.3): the engine is called from OnAudioFilterRead. The
// mix itself is the same Burst code, but this callback is managed: the audio
// thread is held during a collection of the garbage collector.

using CeramicAudio;
using UnityEngine;

public unsafe class CeramicAudioFilterHost : MonoBehaviour
{
    public Engine* engine;

    AudioSource audioSource;

    public void Begin()
    {
        int sampleRate = AudioSettings.outputSampleRate;
        int channels = AudioSettings.speakerMode == AudioSpeakerMode.Mono ? 1 : 2;

        // A source needs a clip to be processed: a short silent one, looping
        int lengthSamples = Mathf.RoundToInt(0.1f * sampleRate);
        AudioClip silentClip = AudioClip.Create("CeramicAudioSilence", lengthSamples, channels, sampleRate, false);
        silentClip.SetData(new float[lengthSamples * channels], 0);

        audioSource = gameObject.GetComponent<AudioSource>();
        audioSource.clip = silentClip;
        audioSource.loop = true;
        // What the engine writes is not affected by the volume of the source
        audioSource.volume = 0f;
        audioSource.Play();
    }

    void OnAudioFilterRead(float[] data, int channels)
    {
        Engine* e = engine;
        if (e == null || data.Length == 0) return;
        fixed (float* p = data)
        {
            CeramicAudioEngine.MixInterleaved(e, p, data.Length / channels, channels);
        }
    }
}
