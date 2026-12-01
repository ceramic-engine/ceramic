// Host of the audio engine on Unity 6000.3 and above: a scriptable audio
// generator. Its real-time part is a struct compiled by Burst, so no managed
// code ever runs on the audio thread, and a collection of the garbage
// collector does not hold it.

#if UNITY_6000_3_OR_NEWER

using CeramicAudio;
using Unity.Burst;
using Unity.Collections.LowLevel.Unsafe;
using Unity.IntegerTime;
using UnityEngine;
using UnityEngine.Audio;
using static UnityEngine.Audio.ProcessorInstance;

namespace CeramicAudio
{
    [BurstCompile(CompileSynchronously = true)]
    public unsafe struct GeneratorRealtime : GeneratorInstance.IRealtime
    {
        [NativeDisableUnsafePtrRestriction]
        public Engine* engine;

        public bool isFinite => false;
        public bool isRealtime => false;
        public DiscreteTime? length => null;

        public void Update(UpdatedDataContext context, Pipe pipe) { }

        public GeneratorInstance.Result Process(in RealtimeContext context, Pipe pipe, ChannelBuffer buffer, GeneratorInstance.Arguments args)
        {
            int frames = buffer.frameCount;
            int channels = buffer.channelCount;
            int mixChannels = channels > Engine.MaxChannels ? Engine.MaxChannels : channels;
            int done = 0;
            while (done < frames)
            {
                int chunk = frames - done;
                if (chunk > Engine.MaxFrames) chunk = Engine.MaxFrames;
                CeramicAudioEngine.MixBlock(engine, chunk, mixChannels);
                float* master = engine->masterBuffer;
                for (int c = 0; c < channels; c++)
                {
                    if (c < mixChannels)
                    {
                        float* source = master + c * chunk;
                        for (int i = 0; i < chunk; i++) buffer[c, done + i] = source[i];
                    }
                    else
                    {
                        for (int i = 0; i < chunk; i++) buffer[c, done + i] = 0f;
                    }
                }
                done += chunk;
            }
            return frames;
        }
    }

    public unsafe struct GeneratorControl : GeneratorInstance.IControl<GeneratorRealtime>
    {
        public void Dispose(ControlContext context, ref GeneratorRealtime realtime) { }

        public void Update(ControlContext context, Pipe pipe) { }

        public Response OnMessage(ControlContext context, Pipe pipe, Message message) => Response.Unhandled;

        public void Configure(ControlContext context, ref GeneratorRealtime realtime, in AudioFormat format, out GeneratorInstance.Setup setup, ref GeneratorInstance.Properties properties)
        {
            // The engine resamples its voices to the rate of the output
            if (realtime.engine != null)
            {
                realtime.engine->sampleRate = (int)format.sampleRate;
            }
            setup = new GeneratorInstance.Setup(format.speakerMode, format.sampleRate);
        }
    }
}

public unsafe class CeramicAudioGenerator : MonoBehaviour, IAudioGenerator
{
    public Engine* engine;

    public bool isFinite => false;
    public bool isRealtime => false;
    public DiscreteTime? length => null;

    public GeneratorInstance CreateInstance(ControlContext context, AudioFormat? nestedConfiguration, CreationParameters creationParameters)
    {
        return context.AllocateGenerator(new GeneratorRealtime { engine = engine }, new GeneratorControl(), nestedConfiguration, creationParameters);
    }
}

#endif
