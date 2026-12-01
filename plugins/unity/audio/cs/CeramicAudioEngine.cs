// The audio engine of ceramic for Unity. Unmanaged C#, compiled by Burst:
// nothing here is an object of the garbage collector, so the audio thread
// can run it without ever being held by a collection.
//
// The engine does the whole mix:
//
//   voices (resampling, pitch, volume, pan)
//     -> summed per bus -> filter worklets of the bus -> volume of the bus
//     -> summed in the master bus (0) -> worklets of master -> volume of master
//     -> output
//
// Threads. The audio thread is the only one that touches the state of the
// mix (voices, busses, chains of worklets). The main thread talks to it
// through a ring of commands that the audio thread empties at the start of
// each block, and hears from it through a ring of events (a voice reached
// its end, a filter processed its first block). Each ring has one writer and
// one reader: no lock, and neither thread ever waits for the other.
//
// What the main thread frees (the samples of a sound, the memory of a
// worklet) is freed two blocks after the command that makes the audio
// thread let go of it was sent, when no block can still be using it.

using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Threading;
using Reflaxe.Burst;
using Unity.Burst;
using Unity.Profiling.LowLevel.Unsafe;

namespace CeramicAudio
{
    public enum CommandType : int
    {
        Play = 1,
        Stop = 2,
        SetVolume = 3,
        SetPan = 4,
        SetPitch = 5,
        SetPosition = 6,
        SetLoop = 7,
        Pause = 8,
        Resume = 9,
        BusVolume = 10,
        AddFilter = 11,
        RemoveFilter = 12,
        SetParams = 13,
        SetLoopRegion = 14,
        SetEnd = 15,
        FadeVolume = 16,
        BusFade = 17,
    }

    public enum EventType : int
    {
        VoiceEnded = 1,
        FilterReady = 2,
    }

    [StructLayout(LayoutKind.Sequential)]
    public unsafe struct Command
    {
        public int type;
        public int slot;
        public int generation;
        public int bus;
        public int intValue;
        public int channels;
        public int frames;
        public float sampleRate;
        public float volume;
        public float pan;
        public float pitch;
        public double position;
        // A second time: the end of a loop, when a sound starts
        public double position2;
        public void* pointer;
        public void* pointer2;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct AudioEvent
    {
        public int type;
        public int id;
        public int generation;
    }

    [StructLayout(LayoutKind.Sequential)]
    public unsafe struct Voice
    {
        public int active;
        public int generation;
        public int paused;
        public int loop;
        public int bus;

        // The samples of the sound: 32 bit floats, interleaved
        public float* data;
        public int frames;
        public int channels;
        public float sampleRate;

        // Where the voice is in its sound, in frames of the sound
        public double position;

        public float volume;
        public float pan;
        public float pitch;

        // The gains the last block ended with: a change of volume or of pan
        // is brought in over a block
        public float gainLeft;
        public float gainRight;
        public int gainsSet;

        // Position in seconds, for the main thread
        public double shadowPosition;

        // The part of the sound the voice loops on, in frames of the sound.
        // loopEnd 0: the end of the sound
        public double loopStart;
        public double loopEnd;
        // Where the voice ends, in frames of the sound. 0: the end of the sound
        public double end;
        // How many times the voice went back to the start of its loop
        public int wraps;

        // The frame of the engine a scheduled voice starts at. 0: right away
        public long startFrame;

        // A fade of the volume that is running: where it goes, and how many
        // frames of the engine it still takes
        public float fadeTarget;
        public int fadeFrames;
    }

    [StructLayout(LayoutKind.Sequential)]
    public unsafe struct FilterEntry
    {
        public int filterId;
        public int announced;
        public global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet* worklet;
    }

    [StructLayout(LayoutKind.Sequential)]
    public unsafe struct Bus
    {
        public float volume;
        public float appliedVolume;
        // A fade of the volume that is running
        public float fadeTarget;
        public int fadeFrames;
        // The highest level that left the bus, after its filters and its
        // volume, since the main thread last read it (see Api.BusPeak)
        public float peak;
        public int peakRead;
        public int peakSeen;
        public int filterCount;
        public FilterEntry* filters;
        // Set while a block is mixed: this bus has voices
        public int hasVoices;
    }

    [StructLayout(LayoutKind.Sequential)]
    public unsafe struct Engine
    {
        public const int VoiceCount = 256;
        public const int BusCount = 64;
        public const int FiltersPerBus = 32;
        public const int CommandCapacity = 8192;
        public const int EventCapacity = 4096;
        public const int MaxFrames = 4096;
        public const int MaxChannels = 8;

        public int sampleRate;

        public Voice* voices;
        public Bus* busses;

        public Command* commands;
        public int commandWrite;
        public int commandRead;
        // Where the main thread writes its next command. The audio thread
        // does not see what is beyond commandWrite: see Publish
        public int commandStaged;

        public AudioEvent* events;
        public int eventWrite;
        public int eventRead;

        // Planar buffers of MaxFrames * MaxChannels samples
        public float* busBuffer;
        public float* masterBuffer;

        // Blocks mixed since the engine was created
        public long blocks;
        // Frames mixed since the engine was created
        public long frames;
        // 1 when the last block was mixed by the managed runtime: Burst did
        // not compile the engine
        public int ranManaged;
        // When the last block started and the longest time between two
        // blocks, in ticks of the profiler clock: a hole in the sound shows
        // there, whatever held the audio thread
        public long lastBlockTicks;
        public long maxGapTicks;
        // The highest level of the master bus, after its filters and its
        // volume, since the main thread last read it (see Api.MasterPeak)
        public float masterPeak;
        public int masterPeakRead;
        public int masterPeakSeen;
        // Set once the main thread asked for the level of a bus: until
        // then the levels of the busses are not computed
        public int metering;
    }

    [BurstCompile(CompileSynchronously = true)]
    public static unsafe class CeramicAudioEngine
    {
        // ------------------------------------------------------------
        // Main thread

        public static Engine* Create(int sampleRate)
        {
            Engine* e = (Engine*)HxMem.Alloc(sizeof(Engine));
            e->sampleRate = sampleRate;
            e->voices = (Voice*)HxMem.Alloc((long)sizeof(Voice) * Engine.VoiceCount);
            e->busses = (Bus*)HxMem.Alloc((long)sizeof(Bus) * Engine.BusCount);
            for (int i = 0; i < Engine.BusCount; i++)
            {
                e->busses[i].volume = 1f;
                e->busses[i].appliedVolume = 1f;
                e->busses[i].filters = (FilterEntry*)HxMem.Alloc((long)sizeof(FilterEntry) * Engine.FiltersPerBus);
            }
            e->commands = (Command*)HxMem.Alloc((long)sizeof(Command) * Engine.CommandCapacity);
            e->events = (AudioEvent*)HxMem.Alloc((long)sizeof(AudioEvent) * Engine.EventCapacity);
            e->busBuffer = (float*)HxMem.Alloc((long)sizeof(float) * Engine.MaxFrames * Engine.MaxChannels);
            e->masterBuffer = (float*)HxMem.Alloc((long)sizeof(float) * Engine.MaxFrames * Engine.MaxChannels);
            return e;
        }

        public static void Destroy(Engine* e)
        {
            if (e == null) return;
            for (int i = 0; i < Engine.BusCount; i++)
            {
                HxMem.Free(e->busses[i].filters);
            }
            HxMem.Free(e->voices);
            HxMem.Free(e->busses);
            HxMem.Free(e->commands);
            HxMem.Free(e->events);
            HxMem.Free(e->busBuffer);
            HxMem.Free(e->masterBuffer);
            HxMem.Free(e);
        }

        /// <summary>
        /// Main thread: writes a command that the audio thread will only see
        /// after Publish. False when the queue is full.
        /// </summary>
        public static bool Stage(Engine* e, ref Command command)
        {
            int write = e->commandStaged;
            int next = (write + 1) % Engine.CommandCapacity;
            if (next == Volatile.Read(ref e->commandRead)) return false;
            e->commands[write] = command;
            e->commandStaged = next;
            return true;
        }

        /// <summary>
        /// Main thread: hands every staged command to the audio thread at
        /// once. It applies all of them at the start of the same block, so
        /// sounds played together start on the same sample.
        /// </summary>
        public static void Publish(Engine* e)
        {
            Volatile.Write(ref e->commandWrite, e->commandStaged);
        }

        /// <summary>
        /// Main thread: a command handed over right away, with what was
        /// staged before it. False when the queue is full.
        /// </summary>
        public static bool Send(Engine* e, ref Command command)
        {
            if (!Stage(e, ref command)) return false;
            Publish(e);
            return true;
        }

        /// <summary>
        /// Main thread: the next event of the audio thread, if any.
        /// </summary>
        public static bool Poll(Engine* e, out AudioEvent result)
        {
            int read = e->eventRead;
            if (read == Volatile.Read(ref e->eventWrite))
            {
                result = default;
                return false;
            }
            result = e->events[read];
            Volatile.Write(ref e->eventRead, (read + 1) % Engine.EventCapacity);
            return true;
        }

        // ------------------------------------------------------------
        // Audio thread

        static void Emit(Engine* e, int type, int id, int generation)
        {
            int write = e->eventWrite;
            int next = (write + 1) % Engine.EventCapacity;
            // Full: the main thread is not reading. The event is lost
            // rather than the audio thread held.
            if (next == Volatile.Read(ref e->eventRead)) return;
            e->events[write].type = type;
            e->events[write].id = id;
            e->events[write].generation = generation;
            Volatile.Write(ref e->eventWrite, next);
        }

        [BurstDiscard]
        static void MarkManaged(ref int flag)
        {
            flag = 1;
        }

        static void ApplyCommands(Engine* e)
        {
            int write = Volatile.Read(ref e->commandWrite);
            int read = e->commandRead;
            while (read != write)
            {
                Command* c = e->commands + read;
                switch ((CommandType)c->type)
                {
                    case CommandType.Play:
                        {
                            Voice* v = e->voices + c->slot;
                            v->active = 1;
                            v->generation = c->generation;
                            v->paused = c->intValue & 1;
                            v->loop = (c->intValue >> 1) & 1;
                            v->bus = c->bus;
                            v->data = (float*)c->pointer;
                            v->frames = c->frames;
                            v->channels = c->channels;
                            v->sampleRate = c->sampleRate;
                            v->volume = c->volume;
                            v->pan = c->pan;
                            v->pitch = c->pitch;
                            v->position = c->position * c->sampleRate;
                            if (v->position < 0) v->position = 0;
                            v->gainsSet = 0;
                            v->shadowPosition = c->position;
                            v->loopStart = 0;
                            v->loopEnd = 0;
                            v->end = 0;
                            v->wraps = 0;
                            v->fadeFrames = 0;
                            v->startFrame = c->position2 > 0 ? (long)(c->position2 * e->sampleRate + 0.5) : 0;
                        }
                        break;
                    case CommandType.SetLoopRegion:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation)
                            {
                                v->loopStart = c->position > 0 ? System.Math.Floor(c->position * v->sampleRate + 0.5) : 0;
                                v->loopEnd = c->position2 > 0 ? System.Math.Floor(c->position2 * v->sampleRate + 0.5) : 0;
                            }
                        }
                        break;
                    case CommandType.SetEnd:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation)
                            {
                                v->end = c->position > 0 ? System.Math.Floor(c->position * v->sampleRate + 0.5) : 0;
                            }
                        }
                        break;
                    case CommandType.FadeVolume:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation)
                            {
                                int fadeFrames = (int)(c->position * e->sampleRate);
                                if (fadeFrames <= 0)
                                {
                                    v->volume = c->volume;
                                    v->fadeFrames = 0;
                                }
                                else
                                {
                                    v->fadeTarget = c->volume;
                                    v->fadeFrames = fadeFrames;
                                }
                            }
                        }
                        break;
                    case CommandType.BusFade:
                        if (c->bus >= 0 && c->bus < Engine.BusCount)
                        {
                            Bus* b = e->busses + c->bus;
                            int fadeFrames = (int)(c->position * e->sampleRate);
                            if (fadeFrames <= 0)
                            {
                                b->volume = c->volume;
                                b->fadeFrames = 0;
                            }
                            else
                            {
                                b->fadeTarget = c->volume;
                                b->fadeFrames = fadeFrames;
                            }
                        }
                        break;
                    case CommandType.Stop:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->active = 0;
                        }
                        break;
                    case CommandType.SetVolume:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation)
                            {
                                v->volume = c->volume;
                                v->fadeFrames = 0;
                            }
                        }
                        break;
                    case CommandType.SetPan:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->pan = c->pan;
                        }
                        break;
                    case CommandType.SetPitch:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->pitch = c->pitch;
                        }
                        break;
                    case CommandType.SetPosition:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation)
                            {
                                v->position = c->position * v->sampleRate;
                                if (v->position < 0) v->position = 0;
                                v->shadowPosition = c->position;
                            }
                        }
                        break;
                    case CommandType.SetLoop:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->loop = c->intValue;
                        }
                        break;
                    case CommandType.Pause:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->paused = 1;
                        }
                        break;
                    case CommandType.Resume:
                        {
                            Voice* v = e->voices + c->slot;
                            if (v->generation == c->generation) v->paused = 0;
                        }
                        break;
                    case CommandType.BusVolume:
                        if (c->bus >= 0 && c->bus < Engine.BusCount)
                        {
                            e->busses[c->bus].volume = c->volume;
                            e->busses[c->bus].fadeFrames = 0;
                        }
                        break;
                    case CommandType.AddFilter:
                        if (c->bus >= 0 && c->bus < Engine.BusCount)
                        {
                            Bus* b = e->busses + c->bus;
                            if (b->filterCount < Engine.FiltersPerBus)
                            {
                                FilterEntry* f = b->filters + b->filterCount;
                                f->filterId = c->intValue;
                                f->announced = 0;
                                f->worklet = (global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet*)c->pointer;
                                b->filterCount++;
                            }
                        }
                        break;
                    case CommandType.RemoveFilter:
                        if (c->bus >= 0 && c->bus < Engine.BusCount)
                        {
                            Bus* b = e->busses + c->bus;
                            for (int i = 0; i < b->filterCount; i++)
                            {
                                if (b->filters[i].filterId == c->intValue)
                                {
                                    for (int k = i; k < b->filterCount - 1; k++)
                                    {
                                        b->filters[k] = b->filters[k + 1];
                                    }
                                    b->filterCount--;
                                    break;
                                }
                            }
                        }
                        break;
                    case CommandType.SetParams:
                        {
                            // Every param of a filter at once: a block never
                            // sees only some of the changes of a batch
                            var w = (global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet*)c->pointer;
                            double* values = (double*)c->pointer2;
                            int count = c->intValue;
                            if (count > w->@params.length) count = w->@params.length;
                            for (int i = 0; i < count; i++)
                            {
                                w->@params.ptr[i] = values[i];
                            }
                        }
                        break;
                }
                read = (read + 1) % Engine.CommandCapacity;
            }
            Volatile.Write(ref e->commandRead, read);
        }

        [MethodImpl(MethodImplOptions.AggressiveInlining)]
        static void TargetGains(Voice* v, out float left, out float right)
        {
            float pan = v->pan < -1f ? -1f : (v->pan > 1f ? 1f : v->pan);
            if (v->channels == 1)
            {
                // Square root law, the one Unity applies to a mono source
                left = v->volume * (float)System.Math.Sqrt((1f - pan) * 0.5f);
                right = v->volume * (float)System.Math.Sqrt((1f + pan) * 0.5f);
            }
            else
            {
                // A stereo sound is balanced
                left = v->volume * (pan > 0f ? 1f - pan : 1f);
                right = v->volume * (pan < 0f ? 1f + pan : 1f);
            }
        }

        /// <summary>
        /// Adds a voice to a planar buffer and moves it forward. Returns
        /// false once the voice reached its end.
        /// </summary>
        static bool MixVoice(Engine* e, Voice* v, float* dest, int frames, int channels)
        {
            // A scheduled voice gives nothing before its frame, then starts on it
            int first = 0;
            if (v->startFrame > 0)
            {
                long wait = v->startFrame - e->frames;
                if (wait >= frames) return true;
                if (wait > 0) first = (int)wait;
                v->startFrame = 0;
            }
            int played = frames - first;

            if (v->fadeFrames > 0)
            {
                int n = played < v->fadeFrames ? played : v->fadeFrames;
                v->volume += (v->fadeTarget - v->volume) * n / v->fadeFrames;
                v->fadeFrames -= n;
            }

            float targetLeft, targetRight;
            TargetGains(v, out targetLeft, out targetRight);
            if (v->gainsSet == 0)
            {
                v->gainLeft = targetLeft;
                v->gainRight = targetRight;
                v->gainsSet = 1;
            }
            float gainLeft = v->gainLeft;
            float gainRight = v->gainRight;
            float stepLeft = (targetLeft - gainLeft) / played;
            float stepRight = (targetRight - gainRight) / played;

            double step = (double)v->sampleRate / e->sampleRate * v->pitch;
            if (step < 0) step = 0;
            double position = v->position;
            int length = v->frames;
            float* data = v->data;
            int sourceChannels = v->channels;
            bool alive = true;

            // The part the voice loops on, and where it ends for good
            double loopStart = v->loopStart;
            double loopEnd = (v->loopEnd > 0 && v->loopEnd < length) ? v->loopEnd : length;
            bool looping = v->loop != 0 && length > 0 && loopEnd > loopStart;
            // A voice ends at its end position unless its loop takes it back
            // before. A voice that is past the end of its loop plays on to
            // the end of the sound before it goes back.
            double end = (v->end > 0 && v->end < length && position < v->end) ? v->end : length;
            bool wraps = looping && position < loopEnd && loopEnd <= end;
            double limit = wraps ? loopEnd : end;

            float* destLeft = dest;
            float* destRight = channels > 1 ? dest + frames : null;

            for (int i = first; i < frames; i++)
            {
                if (position >= limit)
                {
                    if (wraps || (looping && limit >= length))
                    {
                        // What went past the limit is kept: the loop is as long as it says
                        position = loopStart + (position - limit);
                        v->wraps++;
                        end = (v->end > 0 && v->end < length && position < v->end) ? v->end : length;
                        wraps = position < loopEnd && loopEnd <= end;
                        limit = wraps ? loopEnd : end;
                        if (position >= limit)
                        {
                            alive = false;
                            break;
                        }
                    }
                    else
                    {
                        alive = false;
                        break;
                    }
                }

                int index = (int)position;
                float fraction = (float)(position - index);
                int next = index + 1;
                if (next >= limit) next = wraps ? (int)loopStart : index;
                if (next >= length) next = index;

                float left, right;
                if (sourceChannels == 1)
                {
                    float a = data[index];
                    left = a + (data[next] - a) * fraction;
                    right = left;
                }
                else
                {
                    float a = data[index * sourceChannels];
                    left = a + (data[next * sourceChannels] - a) * fraction;
                    float b = data[index * sourceChannels + 1];
                    right = b + (data[next * sourceChannels + 1] - b) * fraction;
                }

                gainLeft += stepLeft;
                gainRight += stepRight;

                if (destRight != null)
                {
                    destLeft[i] += left * gainLeft;
                    destRight[i] += right * gainRight;
                }
                else
                {
                    destLeft[i] += (left * gainLeft + right * gainRight) * 0.5f;
                }

                position += step;
            }

            v->gainLeft = targetLeft;
            v->gainRight = targetRight;
            v->position = position;
            v->shadowPosition = v->sampleRate > 0 ? position / v->sampleRate : 0;
            return alive;
        }

        static void MixBusVoices(Engine* e, int bus, float* dest, int frames, int channels)
        {
            for (int i = 0; i < Engine.VoiceCount; i++)
            {
                Voice* v = e->voices + i;
                if (v->active == 0 || v->paused != 0 || v->bus != bus) continue;
                if (!MixVoice(e, v, dest, frames, channels))
                {
                    v->active = 0;
                    Emit(e, (int)EventType.VoiceEnded, i, v->generation);
                }
            }
        }

        static void RunFilters(Engine* e, Bus* b, float* buffer, int frames, int channels, double time)
        {
            for (int i = 0; i < b->filterCount; i++)
            {
                FilterEntry* f = b->filters + i;
                global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet.process__d(f->worklet, buffer, frames, channels, e->sampleRate, time);
                if (f->announced == 0)
                {
                    f->announced = 1;
                    Emit(e, (int)EventType.FilterReady, f->filterId, 0);
                }
            }
        }

        static void AdvanceFade(Bus* b, int frames)
        {
            if (b->fadeFrames <= 0) return;
            int n = frames < b->fadeFrames ? frames : b->fadeFrames;
            b->volume += (b->fadeTarget - b->volume) * n / b->fadeFrames;
            b->fadeFrames -= n;
        }

        static void Meter(Bus* b, float* buffer, long count)
        {
            // The main thread read the peak: it starts over
            int peakRead = Volatile.Read(ref b->peakRead);
            float peak = peakRead != b->peakSeen ? 0f : b->peak;
            b->peakSeen = peakRead;
            for (long i = 0; i < count; i++)
            {
                float sample = buffer[i];
                if (sample < 0f) sample = -sample;
                if (sample > peak) peak = sample;
            }
            b->peak = peak;
        }

        static void ApplyVolume(Bus* b, float* buffer, int frames, int channels)
        {
            float from = b->appliedVolume;
            float to = b->volume;
            b->appliedVolume = to;
            if (from == 1f && to == 1f) return;
            float step = (to - from) / frames;
            for (int c = 0; c < channels; c++)
            {
                float* p = buffer + c * frames;
                float volume = from;
                for (int i = 0; i < frames; i++)
                {
                    volume += step;
                    p[i] *= volume;
                }
            }
        }

        /// <summary>
        /// Audio thread: mixes one block into `masterBuffer` (planar,
        /// `frames` samples per channel, at most Engine.MaxFrames).
        /// </summary>
        public static void MixBlock(Engine* e, int frames, int channels)
        {
            ApplyCommands(e);

            int mixChannels = channels > 2 ? 2 : channels;
            long count = (long)frames * channels;
            float* master = e->masterBuffer;
            for (long i = 0; i < count; i++) master[i] = 0f;

            double time = e->sampleRate > 0 ? (double)e->frames / e->sampleRate : 0;

            for (int i = 0; i < Engine.BusCount; i++) e->busses[i].hasVoices = 0;
            for (int i = 0; i < Engine.VoiceCount; i++)
            {
                Voice* v = e->voices + i;
                if (v->active != 0 && v->paused == 0 && v->bus >= 0 && v->bus < Engine.BusCount)
                {
                    e->busses[v->bus].hasVoices = 1;
                }
            }

            // Every bus but master: its voices, its filters, its volume,
            // then into master. A bus with filters is processed even when
            // nothing plays on it: a filter may give sound of its own.
            float* busBuffer = e->busBuffer;
            for (int bus = 1; bus < Engine.BusCount; bus++)
            {
                Bus* b = e->busses + bus;
                AdvanceFade(b, frames);
                if (b->hasVoices == 0 && b->filterCount == 0)
                {
                    b->appliedVolume = b->volume;
                    // Silent: a peak that was read starts over
                    if (b->peakSeen != Volatile.Read(ref b->peakRead))
                    {
                        b->peakSeen = b->peakRead;
                        b->peak = 0f;
                    }
                    continue;
                }
                for (long i = 0; i < count; i++) busBuffer[i] = 0f;
                if (b->hasVoices != 0) MixBusVoices(e, bus, busBuffer, frames, mixChannels);
                RunFilters(e, b, busBuffer, frames, channels, time);
                ApplyVolume(b, busBuffer, frames, channels);
                if (e->metering != 0) Meter(b, busBuffer, count);
                for (long i = 0; i < count; i++) master[i] += busBuffer[i];
            }

            // Master: its own voices join what the other busses gave, then
            // its filters and its volume apply to everything
            Bus* masterBus = e->busses;
            if (masterBus->hasVoices != 0) MixBusVoices(e, 0, master, frames, mixChannels);
            RunFilters(e, masterBus, master, frames, channels, time);
            AdvanceFade(masterBus, frames);
            ApplyVolume(masterBus, master, frames, channels);

            // The main thread read the peak: it starts over
            int peakRead = Volatile.Read(ref e->masterPeakRead);
            float peak = peakRead != e->masterPeakSeen ? 0f : e->masterPeak;
            e->masterPeakSeen = peakRead;
            for (long i = 0; i < count; i++)
            {
                float sample = master[i];
                if (sample < 0f) sample = -sample;
                if (sample > peak) peak = sample;
            }
            e->masterPeak = peak;

            long now = ProfilerUnsafeUtility.Timestamp;
            if (e->lastBlockTicks != 0 && now - e->lastBlockTicks > e->maxGapTicks) e->maxGapTicks = now - e->lastBlockTicks;
            e->lastBlockTicks = now;

            e->frames += frames;
            Volatile.Write(ref e->blocks, e->blocks + 1);

            int managed = 0;
            MarkManaged(ref managed);
            e->ranManaged = managed;
        }

        /// <summary>
        /// Audio thread, from managed code: mixes into an interleaved buffer.
        /// </summary>
        [BurstCompile(CompileSynchronously = true)]
        public static void MixInterleaved(Engine* e, float* output, int frames, int channels)
        {
            if (channels > Engine.MaxChannels) channels = Engine.MaxChannels;
            int done = 0;
            while (done < frames)
            {
                int chunk = frames - done;
                if (chunk > Engine.MaxFrames) chunk = Engine.MaxFrames;
                MixBlock(e, chunk, channels);
                float* master = e->masterBuffer;
                for (int c = 0; c < channels; c++)
                {
                    float* source = master + c * chunk;
                    float* target = output + (long)done * channels + c;
                    for (int i = 0; i < chunk; i++)
                    {
                        target[(long)i * channels] = source[i];
                    }
                }
                done += chunk;
            }
        }
    }
}
