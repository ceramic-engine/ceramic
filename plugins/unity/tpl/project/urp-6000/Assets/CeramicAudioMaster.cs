using UnityEngine;
using System.Threading;

/// <summary>
/// The master bus: lives next to the AudioListener, where it gets the final
/// mix (every audio source and every bus, after the audio mixer). What is
/// heard goes through its audio processing hook, then through its volume.
/// </summary>
public class CeramicAudioMaster : MonoBehaviour
{
    // Thread-safe delegate field using volatile
    private volatile MiniLoudUnity.AudioProcessingHook audioProcessingHook;

    /// <summary>
    /// Thread-safe audio processing hook property
    /// </summary>
    public event MiniLoudUnity.AudioProcessingHook OnAudioProcess
    {
        add
        {
            MiniLoudUnity.AudioProcessingHook existingHook;
            MiniLoudUnity.AudioProcessingHook newHook;
            do
            {
                existingHook = audioProcessingHook;
                newHook = existingHook + value;
            } while (Interlocked.CompareExchange(ref audioProcessingHook, newHook, existingHook) != existingHook);
        }
        remove
        {
            MiniLoudUnity.AudioProcessingHook existingHook;
            MiniLoudUnity.AudioProcessingHook newHook;
            do
            {
                existingHook = audioProcessingHook;
                newHook = existingHook - value;
            } while (Interlocked.CompareExchange(ref audioProcessingHook, newHook, existingHook) != existingHook);
        }
    }

    /// <summary>
    /// Volume applied to everything that is heard, after the audio
    /// processing hook.
    /// </summary>
    [System.NonSerialized]
    public volatile float outputVolume = 1f;

    // The volume the last block ended with (audio thread)
    private float appliedVolume = 1f;

    private int sampleRate;

    // Buffer for planar conversion to avoid allocations
    private float[] planarBuffer;

    void Awake()
    {
        sampleRate = AudioSettings.outputSampleRate;
    }

    void OnAudioFilterRead(float[] data, int channels)
    {
        if (data.Length == 0)
            return;

        int samplesPerChannel = data.Length / channels;

        // Copy the delegate reference to ensure thread safety
        MiniLoudUnity.AudioProcessingHook hook = audioProcessingHook;
        if (hook != null)
        {
            if (planarBuffer == null || planarBuffer.Length != data.Length)
            {
                planarBuffer = new float[data.Length];
            }

            MiniLoudUnity.InterleavedToPlanar(data, planarBuffer, samplesPerChannel, channels);
            hook.Invoke(planarBuffer, samplesPerChannel, channels, sampleRate, AudioSettings.dspTime);
            MiniLoudUnity.PlanarToInterleaved(planarBuffer, data, samplesPerChannel, channels);
        }

        appliedVolume = MiniLoudUnity.ApplyVolume(data, samplesPerChannel, channels, appliedVolume, outputVolume);
    }

    void OnDestroy()
    {
        audioProcessingHook = null;
    }
}
