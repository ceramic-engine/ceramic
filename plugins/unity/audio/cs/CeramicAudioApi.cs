// What the managed side of ceramic (its Unity backend) calls, on the main
// thread, to drive the audio engine. Nothing here runs on the audio thread.

using System.Collections.Generic;
using CeramicAudio;
using Reflaxe.Burst;
using UnityEngine;

namespace CeramicAudio
{
    public static unsafe class Api
    {
        struct SoundData
        {
            public float* data;
            public int frames;
            public int channels;
            public int sampleRate;
            public bool used;
        }

        class FilterInfo
        {
            public int bus;
            public HxArena* arena;
            public global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet* worklet;
        }

        struct ClipLoad
        {
            public AudioClip clip;
            public float* data;
            public int frames;
            public int channels;
            public int sampleRate;
            // Frames copied so far
            public int read;
            public bool used;
        }

        struct PendingFree
        {
            // 0: raw memory, 1: arena
            public int kind;
            public void* pointer;
            public long blocks;
        }

        static Engine* engine;
        static GameObject hostObject;
        static bool usesGenerator;

        static readonly List<SoundData> sounds = new List<SoundData>();
        static readonly Stack<int> freeSounds = new Stack<int>();

        static readonly List<ClipLoad> clipLoads = new List<ClipLoad>();
        static readonly Stack<int> freeClipLoads = new Stack<int>();
        // Frames read from a clip in one call: a third of a second at 48 kHz
        const int ClipChunkFrames = 16384;
        static float[] clipChunk;
        static readonly System.Diagnostics.Stopwatch clipTimer = new System.Diagnostics.Stopwatch();

        static readonly int[] generations = new int[Engine.VoiceCount];
        static readonly bool[] slotUsed = new bool[Engine.VoiceCount];
        static readonly int[] slotSound = new int[Engine.VoiceCount];
        static readonly double[] pendingPosition = new double[Engine.VoiceCount];
        static readonly long[] pendingUntil = new long[Engine.VoiceCount];
        static readonly Stack<int> freeSlots = new Stack<int>();

        static readonly Dictionary<int, FilterInfo> filters = new Dictionary<int, FilterInfo>();
        static readonly List<PendingFree> pendingFrees = new List<PendingFree>();
        static readonly Queue<Command> overflow = new Queue<Command>();
        // Voices whose position was set by a command that the audio thread
        // has not been given yet
        static readonly List<int> stagedPositions = new List<int>();
        // In pendingUntil and PendingFree.blocks: the command is not with
        // the audio thread yet
        const long Staged = long.MaxValue - 1;
        static readonly Queue<int> endedHandles = new Queue<int>();
        static readonly Queue<int> readyFilters = new Queue<int>();

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            // (the memory of a previous run of the editor is left to the
            // system: its audio thread may still have been in a block)
            engine = null;
            hostObject = null;
            sounds.Clear();
            freeSounds.Clear();
            clipLoads.Clear();
            freeClipLoads.Clear();
            freeSlots.Clear();
            filters.Clear();
            pendingFrees.Clear();
            overflow.Clear();
            stagedPositions.Clear();
            endedHandles.Clear();
            readyFilters.Clear();
            for (int i = 0; i < Engine.VoiceCount; i++)
            {
                generations[i] = 0;
                slotUsed[i] = false;
            }
        }

        /// <summary>
        /// Creates the engine and the object that plays what it mixes.
        /// </summary>
        /// <param name="filterHost">Use OnAudioFilterRead even where a
        /// scriptable generator could be used.</param>
        public static void Init(bool filterHost)
        {
            if (engine != null) return;

            engine = CeramicAudioEngine.Create(AudioSettings.outputSampleRate);
            for (int i = Engine.VoiceCount - 1; i >= 0; i--) freeSlots.Push(i);

            hostObject = new GameObject("CeramicAudio");
            Object.DontDestroyOnLoad(hostObject);
            AudioSource source = hostObject.AddComponent<AudioSource>();
            source.playOnAwake = false;
            source.spatialBlend = 0f;

            usesGenerator = false;
#if UNITY_6000_3_OR_NEWER
            if (!filterHost)
            {
                CeramicAudioGenerator generator = hostObject.AddComponent<CeramicAudioGenerator>();
                generator.engine = engine;
                source.generator = generator;
                source.Play();
                usesGenerator = true;
            }
#endif
            if (!usesGenerator)
            {
                CeramicAudioFilterHost host = hostObject.AddComponent<CeramicAudioFilterHost>();
                host.engine = engine;
                host.Begin();
            }
        }

        /// <summary>True when the engine is hosted by a scriptable audio
        /// generator: no managed code runs on the audio thread.</summary>
        public static bool UsesGenerator() { return usesGenerator; }

        /// <summary>Blocks mixed since the engine was created.</summary>
        public static double Blocks() { return engine != null ? (double)System.Threading.Volatile.Read(ref engine->blocks) : 0; }

        /// <summary>True when the last block was mixed by the managed
        /// runtime: Burst did not compile the engine.</summary>
        public static bool RanManaged() { return engine != null && engine->ranManaged != 0; }

        /// <summary>The longest time between two blocks since the last
        /// call of ResetMaxBlockGap, in milliseconds.</summary>
        public static double MaxBlockGap()
        {
            if (engine == null) return 0;
            var ratio = Unity.Profiling.LowLevel.Unsafe.ProfilerUnsafeUtility.TimestampToNanosecondsConversionRatio;
            return (double)System.Threading.Volatile.Read(ref engine->maxGapTicks) * ratio.Numerator / ratio.Denominator / 1000000.0;
        }

        public static void ResetMaxBlockGap()
        {
            if (engine != null) System.Threading.Volatile.Write(ref engine->maxGapTicks, 0);
        }

        public static int OutputSampleRate() { return engine != null ? engine->sampleRate : 0; }

        /// <summary>
        /// The share of the audio thread's time that Unity reports as used
        /// (0 to 1), in the editor. -1 where it is not known.
        /// </summary>
        public static float DspLoad()
        {
#if UNITY_EDITOR
            System.Type stats = System.Type.GetType("UnityEditor.UnityStats, UnityEditor");
            System.Reflection.PropertyInfo load = stats != null ? stats.GetProperty("audioDSPLoad") : null;
            return load != null ? System.Convert.ToSingle(load.GetValue(null)) : -1f;
#else
            return -1f;
#endif
        }

        static void Send(ref Command command)
        {
            if (engine == null) return;
            // Kept in order: nothing overtakes a command that is waiting
            // Staged: the audio thread gets the commands of a frame all at
            // once (see Flush)
            if (overflow.Count > 0 || !CeramicAudioEngine.Stage(engine, ref command))
            {
                overflow.Enqueue(command);
            }
        }

        static void FreeLater(int kind, void* pointer)
        {
            pendingFrees.Add(new PendingFree { kind = kind, pointer = pointer, blocks = Staged });
        }

        /// <summary>
        /// To call at the end of a frame: hands the commands of that frame to
        /// the audio thread, all at once. It applies them at the start of the
        /// same block: sounds played in the same frame start on the same
        /// sample, and a sound never plays a block without the settings that
        /// came with it.
        /// </summary>
        public static void Flush()
        {
            if (engine == null) return;

            while (overflow.Count > 0)
            {
                Command command = overflow.Peek();
                if (!CeramicAudioEngine.Stage(engine, ref command)) break;
                overflow.Dequeue();
            }
            CeramicAudioEngine.Publish(engine);

            // Commands still waiting for room: what depends on them waits too
            if (overflow.Count > 0) return;

            // Now that the audio thread has every command, count from here
            // the blocks after which it has applied them
            long current = System.Threading.Volatile.Read(ref engine->blocks);
            for (int i = 0; i < pendingFrees.Count; i++)
            {
                PendingFree p = pendingFrees[i];
                if (p.blocks == Staged)
                {
                    p.blocks = current;
                    pendingFrees[i] = p;
                }
            }
            for (int i = 0; i < stagedPositions.Count; i++)
            {
                int slot = stagedPositions[i];
                if (pendingUntil[slot] == Staged) pendingUntil[slot] = current + 2;
            }
            stagedPositions.Clear();
        }

        /// <summary>
        /// To call once per frame: hears from the audio thread, and frees
        /// what it does not use anymore.
        /// </summary>
        public static void Update()
        {
            if (engine == null) return;

            // Whatever was asked since the last Flush
            Flush();

            AudioEvent audioEvent;
            while (CeramicAudioEngine.Poll(engine, out audioEvent))
            {
                if (audioEvent.type == (int)EventType.VoiceEnded)
                {
                    int slot = audioEvent.id;
                    if (slotUsed[slot] && generations[slot] == audioEvent.generation)
                    {
                        slotUsed[slot] = false;
                        freeSlots.Push(slot);
                        endedHandles.Enqueue(audioEvent.generation * Engine.VoiceCount + slot);
                    }
                }
                else if (audioEvent.type == (int)EventType.FilterReady)
                {
                    readyFilters.Enqueue(audioEvent.id);
                }
            }

            // Freed two blocks after the audio thread was told to let go
            if (pendingFrees.Count > 0)
            {
                long blocks = System.Threading.Volatile.Read(ref engine->blocks);
                for (int i = pendingFrees.Count - 1; i >= 0; i--)
                {
                    PendingFree p = pendingFrees[i];
                    if (p.blocks != Staged && blocks >= p.blocks + 2)
                    {
                        if (p.kind == 1) HxArena.Destroy((HxArena*)p.pointer);
                        else HxMem.Free(p.pointer);
                        pendingFrees.RemoveAt(i);
                    }
                }
            }
        }

        /// <summary>The handle of a sound that reached its end, or -1.</summary>
        public static int PollEnded() { return endedHandles.Count > 0 ? endedHandles.Dequeue() : -1; }

        /// <summary>The id of a filter that processed its first block, or -1.</summary>
        public static int PollFilterReady() { return readyFilters.Count > 0 ? readyFilters.Dequeue() : -1; }

        // ------------------------------------------------------------
        // Sounds

        /// <summary>
        /// Keeps a copy of interleaved samples. Returns the id of the sound.
        /// </summary>
        public static int CreateSound(float[] interleaved, int frames, int channels, int sampleRate)
        {
            if (interleaved == null || channels <= 0 || frames < 0) return -1;
            long count = (long)frames * channels;
            if (count > interleaved.Length) frames = interleaved.Length / channels;
            count = (long)frames * channels;
            float* data = (float*)HxMem.Alloc((count > 0 ? count : 1) * sizeof(float));
            for (long i = 0; i < count; i++) data[i] = interleaved[i];

            return AddSound(data, frames, channels, sampleRate);
        }

        static int AddSound(float* data, int frames, int channels, int sampleRate)
        {
            SoundData sound = new SoundData { data = data, frames = frames, channels = channels, sampleRate = sampleRate, used = true };
            if (freeSounds.Count > 0)
            {
                int id = freeSounds.Pop();
                sounds[id] = sound;
                return id;
            }
            sounds.Add(sound);
            return sounds.Count - 1;
        }

        /// <summary>What ContinueSoundFromClip returns while there is more to do.</summary>
        public const int ClipPending = -2;

        /// <summary>
        /// Starts to make a sound from the samples of a clip. Nothing is
        /// read yet: ContinueSoundFromClip does it, a part at a time. Returns
        /// what to give it, or -1.
        /// </summary>
        public static int BeginSoundFromClip(AudioClip clip)
        {
            if (clip == null) return -1;
            ClipLoad load = new ClipLoad { clip = clip, used = true };
            if (freeClipLoads.Count > 0)
            {
                int free = freeClipLoads.Pop();
                clipLoads[free] = load;
                return free;
            }
            clipLoads.Add(load);
            return clipLoads.Count - 1;
        }

        /// <summary>
        /// Goes on with a sound started by BeginSoundFromClip, for about
        /// the given time (0 or less: to the end). Returns the id of the
        /// sound once it is whole, ClipPending while it is not, or -1 if
        /// the samples cannot be read (a clip that is streamed or not
        /// decompressed on load). After anything but ClipPending, the load
        /// is over and must not be continued again.
        ///
        /// A clip imported with "Load In Background" is decoded by Unity
        /// away from the main thread, and nothing here waits for it. Any
        /// other clip is decoded at once by the first call, however long
        /// that takes.
        /// </summary>
        public static int ContinueSoundFromClip(int load, double seconds)
        {
            if (load < 0 || load >= clipLoads.Count || !clipLoads[load].used) return -1;
            ClipLoad state = clipLoads[load];
            AudioClip clip = state.clip;
            if (clip == null) return EndClipLoad(load, state, false);

            if (state.data == null)
            {
                AudioDataLoadState loaded = clip.loadState;
                if (loaded == AudioDataLoadState.Unloaded)
                {
                    clip.LoadAudioData();
                    loaded = clip.loadState;
                }
                if (loaded == AudioDataLoadState.Loading) return ClipPending;
                if (loaded != AudioDataLoadState.Loaded) return EndClipLoad(load, state, false);

                state.frames = clip.samples;
                state.channels = clip.channels;
                state.sampleRate = clip.frequency;
                if (state.channels <= 0 || state.frames < 0) return EndClipLoad(load, state, false);
                long count = (long)state.frames * state.channels;
                state.data = (float*)HxMem.Alloc((count > 0 ? count : 1) * sizeof(float));
                clipLoads[load] = state;
            }

            clipTimer.Restart();
            while (state.read < state.frames)
            {
                int frames = state.frames - state.read;
                if (frames > ClipChunkFrames) frames = ClipChunkFrames;
                // GetData fills the whole array it is given, and starts again
                // from the first sample past the end of the clip: the array
                // of the last part is no longer than what is left
                float[] chunk;
                if (frames == ClipChunkFrames)
                {
                    if (clipChunk == null || clipChunk.Length != ClipChunkFrames * state.channels)
                    {
                        clipChunk = new float[ClipChunkFrames * state.channels];
                    }
                    chunk = clipChunk;
                }
                else
                {
                    chunk = new float[frames * state.channels];
                }
                if (!clip.GetData(chunk, state.read)) return EndClipLoad(load, state, false);
                long bytes = (long)chunk.Length * sizeof(float);
                fixed (float* source = chunk)
                {
                    System.Buffer.MemoryCopy(source, state.data + (long)state.read * state.channels, bytes, bytes);
                }
                state.read += frames;
                if (seconds > 0 && clipTimer.Elapsed.TotalSeconds >= seconds) break;
            }
            clipLoads[load] = state;

            if (state.read < state.frames) return ClipPending;
            return EndClipLoad(load, state, true);
        }

        /// <summary>
        /// Gives up a sound started by BeginSoundFromClip that is still
        /// pending.
        /// </summary>
        public static void CancelSoundFromClip(int load)
        {
            if (load < 0 || load >= clipLoads.Count || !clipLoads[load].used) return;
            EndClipLoad(load, clipLoads[load], false);
        }

        static int EndClipLoad(int load, ClipLoad state, bool success)
        {
            int id = -1;
            // The audio thread never saw these samples: freed at once
            if (success) id = AddSound(state.data, state.frames, state.channels, state.sampleRate);
            else if (state.data != null) HxMem.Free(state.data);
            clipLoads[load] = new ClipLoad();
            freeClipLoads.Push(load);
            return id;
        }

        static bool ValidSound(int id) { return id >= 0 && id < sounds.Count && sounds[id].used; }

        public static void DestroySound(int id)
        {
            if (!ValidSound(id)) return;
            for (int slot = 0; slot < Engine.VoiceCount; slot++)
            {
                if (slotUsed[slot] && slotSound[slot] == id) Stop(generations[slot] * Engine.VoiceCount + slot);
            }
            SoundData sound = sounds[id];
            FreeLater(0, sound.data);
            sound.used = false;
            sound.data = null;
            sounds[id] = sound;
            freeSounds.Push(id);
        }

        public static int SoundFrames(int id) { return ValidSound(id) ? sounds[id].frames : 0; }
        public static int SoundChannels(int id) { return ValidSound(id) ? sounds[id].channels : 0; }
        public static int SoundSampleRate(int id) { return ValidSound(id) ? sounds[id].sampleRate : 0; }

        public static double SoundDuration(int id)
        {
            return ValidSound(id) && sounds[id].sampleRate > 0 ? (double)sounds[id].frames / sounds[id].sampleRate : 0;
        }

        /// <summary>A copy of the samples of a sound, interleaved.</summary>
        public static float[] SoundSamples(int id)
        {
            if (!ValidSound(id)) return null;
            SoundData sound = sounds[id];
            long count = (long)sound.frames * sound.channels;
            float[] result = new float[count];
            for (long i = 0; i < count; i++) result[i] = sound.data[i];
            return result;
        }

        // ------------------------------------------------------------
        // Voices

        static bool Valid(int handle, out int slot, out int generation)
        {
            slot = 0;
            generation = 0;
            if (handle < 0 || engine == null) return false;
            slot = handle % Engine.VoiceCount;
            generation = handle / Engine.VoiceCount;
            return slotUsed[slot] && generations[slot] == generation;
        }

        /// <summary>
        /// Plays a sound. Returns a handle, or -1 if it cannot be played
        /// (unknown sound, or every voice is taken).
        /// </summary>
        public static int Play(int sound, float volume, float pan, float pitch, double position, bool loop, int bus)
        {
            return PlayAt(sound, volume, pan, pitch, position, loop, bus, 0);
        }

        /// <summary>
        /// The highest level of the master bus since this was last called,
        /// after its filters and its volume: what leaves the engine. Read
        /// here, it does not depend on what the audio output does with it.
        /// </summary>
        public static float MasterPeak()
        {
            if (engine == null) return 0f;
            float peak = engine->masterPeak;
            System.Threading.Volatile.Write(ref engine->masterPeakRead, engine->masterPeakRead + 1);
            return peak;
        }

        /// <summary>
        /// The highest level of a bus since this was last called for it,
        /// after its filters and its volume. The engine starts to compute
        /// the levels of the busses the first time this is called.
        /// </summary>
        public static float BusPeak(int bus)
        {
            if (engine == null || bus < 0 || bus >= Engine.BusCount) return 0f;
            if (bus == 0) return MasterPeak();
            if (engine->metering == 0)
            {
                System.Threading.Volatile.Write(ref engine->metering, 1);
                return 0f;
            }
            Bus* b = engine->busses + bus;
            float peak = b->peak;
            System.Threading.Volatile.Write(ref b->peakRead, b->peakRead + 1);
            return peak;
        }

        /// <summary>
        /// The time of the engine, in seconds: how much sound it produced.
        /// It moves forward by one audio block at a time.
        /// </summary>
        public static double Time()
        {
            if (engine == null || engine->sampleRate <= 0) return 0;
            return (double)System.Threading.Volatile.Read(ref engine->frames) / engine->sampleRate;
        }

        /// <summary>
        /// Plays a sound that starts at the given time of the engine (see
        /// Time), to the sample. A time that is past, or 0, starts it with
        /// the next block.
        /// </summary>
        public static int PlayAt(int sound, float volume, float pan, float pitch, double position, bool loop, int bus, double time)
        {
            if (engine == null || !ValidSound(sound) || freeSlots.Count == 0) return -1;
            if (bus < 0 || bus >= Engine.BusCount) bus = 0;
            SoundData data = sounds[sound];

            int slot = freeSlots.Pop();
            int generation = (generations[slot] + 1) & 0x3FFFFF;
            if (generation == 0) generation = 1;
            generations[slot] = generation;
            slotUsed[slot] = true;
            slotSound[slot] = sound;
            pendingPosition[slot] = position;
            // Until the audio thread has taken the command
            pendingUntil[slot] = long.MaxValue;

            Command command = new Command
            {
                type = (int)CommandType.Play,
                slot = slot,
                generation = generation,
                bus = bus,
                intValue = loop ? 2 : 0,
                channels = data.channels,
                frames = data.frames,
                sampleRate = data.sampleRate,
                volume = volume,
                pan = pan,
                pitch = pitch,
                position = position,
                position2 = time,
                pointer = data.data
            };
            Send(ref command);
            return generation * Engine.VoiceCount + slot;
        }

        static void SendVoice(int handle, CommandType type, float volume, float pan, float pitch, double position, int intValue)
        {
            int slot, generation;
            if (!Valid(handle, out slot, out generation)) return;
            Command command = new Command
            {
                type = (int)type,
                slot = slot,
                generation = generation,
                volume = volume,
                pan = pan,
                pitch = pitch,
                position = position,
                intValue = intValue
            };
            Send(ref command);
        }

        public static void Stop(int handle)
        {
            int slot, generation;
            if (!Valid(handle, out slot, out generation)) return;
            SendVoice(handle, CommandType.Stop, 0, 0, 0, 0, 0);
            slotUsed[slot] = false;
            freeSlots.Push(slot);
        }

        public static void Pause(int handle) { SendVoice(handle, CommandType.Pause, 0, 0, 0, 0, 0); }
        public static void Resume(int handle) { SendVoice(handle, CommandType.Resume, 0, 0, 0, 0, 0); }
        public static void SetVolume(int handle, float volume) { SendVoice(handle, CommandType.SetVolume, volume, 0, 0, 0, 0); }
        public static void SetPan(int handle, float pan) { SendVoice(handle, CommandType.SetPan, 0, pan, 0, 0, 0); }
        public static void SetPitch(int handle, float pitch) { SendVoice(handle, CommandType.SetPitch, 0, 0, pitch, 0, 0); }
        public static void SetLoop(int handle, bool loop) { SendVoice(handle, CommandType.SetLoop, 0, 0, 0, 0, loop ? 1 : 0); }

        /// <summary>
        /// The part of its sound a voice loops on, in seconds. An end of 0
        /// or less is the end of the sound.
        /// </summary>
        public static void SetLoopRegion(int handle, double start, double end)
        {
            int slot, generation;
            if (!Valid(handle, out slot, out generation)) return;
            Command command = new Command
            {
                type = (int)CommandType.SetLoopRegion,
                slot = slot,
                generation = generation,
                position = start,
                position2 = end
            };
            Send(ref command);
        }

        /// <summary>Where a voice ends, in seconds. 0 or less is the end of its sound.</summary>
        public static void SetEndPosition(int handle, double position)
        {
            SendVoice(handle, CommandType.SetEnd, 0, 0, 0, position, 0);
        }

        /// <summary>Brings the volume of a voice to a value over a duration, in the engine.</summary>
        public static void FadeVolume(int handle, float volume, double duration)
        {
            SendVoice(handle, CommandType.FadeVolume, volume, 0, 0, duration, 0);
        }

        /// <summary>Brings the volume of a bus to a value over a duration, in the engine.</summary>
        public static void FadeBusVolume(int bus, float volume, double duration)
        {
            if (bus < 0 || bus >= Engine.BusCount) return;
            Command command = new Command { type = (int)CommandType.BusFade, bus = bus, volume = volume, position = duration };
            Send(ref command);
        }

        public static void SetPosition(int handle, double position)
        {
            int slot, generation;
            if (!Valid(handle, out slot, out generation)) return;
            SendVoice(handle, CommandType.SetPosition, 0, 0, 0, position, 0);
            // What is read back until the audio thread has applied it
            pendingPosition[slot] = position;
            pendingUntil[slot] = Staged;
            stagedPositions.Add(slot);
        }

        public static bool IsValid(int handle)
        {
            int slot, generation;
            return Valid(handle, out slot, out generation);
        }

        /// <summary>The position of a sound that is playing, in seconds.</summary>
        public static double GetPosition(int handle)
        {
            int slot, generation;
            if (!Valid(handle, out slot, out generation)) return 0;
            Voice* voice = engine->voices + slot;
            long blocks = System.Threading.Volatile.Read(ref engine->blocks);
            if (voice->generation != generation || blocks < pendingUntil[slot] && pendingUntil[slot] != long.MaxValue)
            {
                return pendingPosition[slot];
            }
            if (pendingUntil[slot] == long.MaxValue) pendingUntil[slot] = 0;
            return voice->shadowPosition;
        }

        // ------------------------------------------------------------
        // Busses and filters

        public static void SetBusVolume(int bus, float volume)
        {
            if (bus < 0 || bus >= Engine.BusCount) return;
            Command command = new Command { type = (int)CommandType.BusVolume, bus = bus, volume = volume };
            Send(ref command);
        }

        /// <summary>
        /// Creates the worklet of a filter and adds it to a bus. False if
        /// the worklet class is unknown, or the bus cannot take more filters.
        /// </summary>
        public static bool AddFilter(int bus, int filterId, int typeId, double[] values, int count)
        {
            if (engine == null || bus < 0 || bus >= Engine.BusCount || filters.ContainsKey(filterId)) return false;

            HxArena* arena = HxArena.Create();
            var worklet = global::CeramicAudio.Worklets.AudioWorkletFactory.create(arena, typeId, filterId, bus);
            if (worklet == null)
            {
                HxArena.Destroy(arena);
                return false;
            }
            int length = worklet->@params.length;
            for (int i = 0; i < length && i < count && values != null && i < values.Length; i++)
            {
                worklet->@params.ptr[i] = values[i];
            }

            filters[filterId] = new FilterInfo { bus = bus, arena = arena, worklet = worklet };
            Command command = new Command { type = (int)CommandType.AddFilter, bus = bus, intValue = filterId, pointer = worklet };
            Send(ref command);
            return true;
        }

        public static void RemoveFilter(int filterId)
        {
            FilterInfo info;
            if (!filters.TryGetValue(filterId, out info)) return;
            filters.Remove(filterId);
            Command command = new Command { type = (int)CommandType.RemoveFilter, bus = info.bus, intValue = filterId };
            Send(ref command);
            FreeLater(1, info.arena);
        }

        /// <summary>
        /// Gives a filter new values for all its params at once.
        /// </summary>
        public static void SetFilterParams(int filterId, double[] values, int count)
        {
            FilterInfo info;
            if (values == null || count <= 0 || !filters.TryGetValue(filterId, out info)) return;
            if (count > values.Length) count = values.Length;
            double* copy = (double*)HxMem.Alloc((long)count * sizeof(double));
            for (int i = 0; i < count; i++) copy[i] = values[i];
            Command command = new Command { type = (int)CommandType.SetParams, intValue = count, pointer = info.worklet, pointer2 = copy };
            Send(ref command);
            FreeLater(0, copy);
        }
    }
}
