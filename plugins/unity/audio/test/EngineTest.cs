// Tests of the audio engine of ceramic for Unity, run with plain .NET (the
// engine is unsafe C# that needs nothing of Unity to run): what it mixes,
// then the hand over between a thread that mixes and a thread that sends
// commands as fast as it can.

using System;
using System.Collections.Generic;
using System.Threading;
using CeramicAudio;
using Reflaxe.Burst;

unsafe static class EngineTest
{
    const int Rate = 44100;
    const int Frames = 512;

    static int checks = 0;
    static int failures = 0;

    static void Check(string name, bool ok)
    {
        checks++;
        if (!ok)
        {
            failures++;
            Console.WriteLine("FAILED " + name);
        }
    }

    static bool About(double value, double expected)
    {
        return Math.Abs(value - expected) <= 0.02 * Math.Max(1e-9, Math.Abs(expected)) + 1e-6;
    }

    static float* Sine(int frames, int channels, double frequency, float amplitude)
    {
        float* data = (float*)HxMem.Alloc((long)frames * channels * sizeof(float));
        for (int i = 0; i < frames; i++)
        {
            float v = amplitude * (float)Math.Sin(2.0 * Math.PI * frequency * i / Rate);
            for (int c = 0; c < channels; c++) data[i * channels + c] = v;
        }
        return data;
    }

    // The ring of commands is full when the audio thread did not run for a
    // while: the command waits, it is never dropped (the facade of the
    // engine keeps such commands in a queue of its own)
    static void Send(Engine* e, ref Command c)
    {
        if (!staging)
        {
            while (!CeramicAudioEngine.Send(e, ref c)) Thread.Yield();
            return;
        }
        // Staged, the way the facade does: the audio thread gets a batch of
        // commands at once. When the ring is full, what is staged is handed
        // over to make room
        while (!CeramicAudioEngine.Stage(e, ref c))
        {
            CeramicAudioEngine.Publish(e);
            Thread.Yield();
        }
    }

    // When true, commands are staged and wait for a call of Publish
    static bool staging;

    static void Play(Engine* e, int slot, int generation, float* data, int frames, int channels, float volume, float pan, float pitch, double position, bool loop, int bus)
    {
        Command c = new Command
        {
            type = (int)CommandType.Play, slot = slot, generation = generation, bus = bus, intValue = loop ? 2 : 0,
            channels = channels, frames = frames, sampleRate = Rate, volume = volume, pan = pan, pitch = pitch,
            position = position, pointer = data
        };
        Send(e, ref c);
    }

    static void Voice(Engine* e, CommandType type, int slot, int generation, float value = 0, double position = 0, int intValue = 0)
    {
        Command c = new Command { type = (int)type, slot = slot, generation = generation, volume = value, pan = value, pitch = value, position = position, intValue = intValue };
        Send(e, ref c);
    }

    static void BusVolume(Engine* e, int bus, float volume)
    {
        Command c = new Command { type = (int)CommandType.BusVolume, bus = bus, volume = volume };
        Send(e, ref c);
    }

    // Mixes blocks and gives the peak of each channel over the last ones
    static void Mix(Engine* e, float* output, int blocks, out float left, out float right)
    {
        left = 0;
        right = 0;
        for (int b = 0; b < blocks; b++)
        {
            CeramicAudioEngine.MixInterleaved(e, output, Frames, 2);
            if (b < blocks - 4) continue;
            for (int i = 0; i < Frames; i++)
            {
                left = Math.Max(left, Math.Abs(output[i * 2]));
                right = Math.Max(right, Math.Abs(output[i * 2 + 1]));
            }
        }
    }

    static global::CeramicAudio.Worklets.ceramic.AudioFilterWorklet* AddFilter(Engine* e, int bus, int filterId, int typeId, double[] values, out HxArena* arena)
    {
        arena = HxArena.Create();
        var w = global::CeramicAudio.Worklets.AudioWorkletFactory.create(arena, typeId, filterId, bus);
        for (int i = 0; i < values.Length && i < w->@params.length; i++) w->@params.ptr[i] = values[i];
        Command c = new Command { type = (int)CommandType.AddFilter, bus = bus, intValue = filterId, pointer = w };
        Send(e, ref c);
        return w;
    }

    static void RemoveFilter(Engine* e, int bus, int filterId)
    {
        Command c = new Command { type = (int)CommandType.RemoveFilter, bus = bus, intValue = filterId };
        Send(e, ref c);
    }

    static void Levels()
    {
        Engine* e = CeramicAudioEngine.Create(Rate);
        float* output = (float*)HxMem.Alloc(Frames * 2 * sizeof(float));
        float* mono = Sine(Rate, 1, 6000, 0.5f);
        float* stereo = Sine(Rate, 2, 6000, 0.5f);
        float l, r;
        double center = 0.5 * Math.Sqrt(0.5);

        Mix(e, output, 8, out l, out r);
        Check("silence when nothing plays", l == 0 && r == 0);

        Play(e, 0, 1, mono, Rate, 1, 1f, 0f, 1f, 0, true, 1);
        Mix(e, output, 8, out l, out r);
        Check("a mono sound at the center (" + l + ")", About(l, center) && About(r, center));

        Voice(e, CommandType.SetPan, 0, 1, -1f);
        Mix(e, output, 8, out l, out r);
        Check("a mono sound on the left (" + l + ", " + r + ")", About(l, 0.5) && r < 0.001);

        Voice(e, CommandType.SetPan, 0, 1, 0f);
        Voice(e, CommandType.SetVolume, 0, 1, 0.5f);
        Mix(e, output, 8, out l, out r);
        Check("volume of a voice (" + l + ")", About(l, center * 0.5));
        Voice(e, CommandType.SetVolume, 0, 1, 1f);

        BusVolume(e, 1, 0.5f);
        Mix(e, output, 8, out l, out r);
        Check("volume of a bus (" + l + ")", About(l, center * 0.5));

        BusVolume(e, 0, 0.5f);
        Mix(e, output, 8, out l, out r);
        Check("volume of master on top (" + l + ")", About(l, center * 0.25));
        BusVolume(e, 0, 1f);
        BusVolume(e, 1, 1f);

        // A command for another generation of the slot is ignored
        Voice(e, CommandType.SetVolume, 0, 7, 0f);
        Voice(e, CommandType.Stop, 0, 7);
        Mix(e, output, 8, out l, out r);
        Check("a command of a former voice of the slot is ignored (" + l + ")", About(l, center));

        // Filters: low pass at 100 Hz on the bus, then on master
        HxArena* arena;
        AddFilter(e, 1, 10, 0, new double[] { 100, 1, 0.707 }, out arena);
        Mix(e, output, 40, out l, out r);
        Check("a low pass on the bus removes the tone (" + l + ")", l < center * 0.1);
        AudioEvent ev;
        bool ready = false;
        while (CeramicAudioEngine.Poll(e, out ev)) if (ev.type == (int)EventType.FilterReady && ev.id == 10) ready = true;
        Check("the filter tells it is processing", ready);
        RemoveFilter(e, 1, 10);
        Mix(e, output, 8, out l, out r);
        Check("the tone is back once the filter is removed (" + l + ")", About(l, center));
        HxArena.Destroy(arena);

        AddFilter(e, 0, 11, 0, new double[] { 100, 1, 0.707 }, out arena);
        Mix(e, output, 40, out l, out r);
        Check("a low pass on master removes the tone of another bus (" + l + ")", l < center * 0.1);
        RemoveFilter(e, 0, 11);
        Mix(e, output, 8, out l, out r);
        HxArena.Destroy(arena);

        // A filter that gives a tone of its own follows the volume of its bus
        AddFilter(e, 2, 12, 2, new double[] { 0.25 }, out arena);
        Voice(e, CommandType.Pause, 0, 1);
        Mix(e, output, 8, out l, out r);
        Check("a filter is processed on a bus where nothing plays (" + l + ")", About(l, 0.25));
        BusVolume(e, 2, 0.5f);
        Mix(e, output, 8, out l, out r);
        Check("the volume of a bus comes after its filters (" + l + ")", About(l, 0.125));
        RemoveFilter(e, 2, 12);
        Mix(e, output, 8, out l, out r);
        Check("a paused voice is silent (" + l + ")", l < 0.0001);
        HxArena.Destroy(arena);
        Voice(e, CommandType.Resume, 0, 1);

        // Position, loop and end
        Voice(e, CommandType.SetPosition, 0, 1, 0, 0.5);
        Mix(e, output, 1, out l, out r);
        double position = e->voices[0].shadowPosition;
        Check("position after a seek (" + position + ")", position > 0.5 && position < 0.53);
        Mix(e, output, 86, out l, out r);
        position = e->voices[0].shadowPosition;
        Check("the position of a looping voice stays within the sound (" + position + ")", position >= 0 && position < 1.0);
        Voice(e, CommandType.SetLoop, 0, 1, 0, 0, 0);
        bool ended = false;
        for (int i = 0; i < 100 && !ended; i++)
        {
            Mix(e, output, 1, out l, out r);
            while (CeramicAudioEngine.Poll(e, out ev)) if (ev.type == (int)EventType.VoiceEnded && ev.id == 0 && ev.generation == 1) ended = true;
        }
        Check("a voice that stops looping reaches its end", ended);
        Mix(e, output, 8, out l, out r);
        Check("silence once it is over (" + l + ")", l == 0);

        // Stereo, pitch, many voices
        Play(e, 1, 1, stereo, Rate, 2, 1f, 0f, 1f, 0, true, 0);
        Mix(e, output, 8, out l, out r);
        Check("a stereo sound at the center keeps its level (" + l + ")", About(l, 0.5) && About(r, 0.5));
        Voice(e, CommandType.SetPan, 1, 1, 0.5f);
        Mix(e, output, 8, out l, out r);
        Check("a stereo sound is balanced (" + l + ", " + r + ")", About(l, 0.25) && About(r, 0.5));
        Voice(e, CommandType.Stop, 1, 1);

        for (int i = 0; i < 40; i++) Play(e, 10 + i, 1, mono, Rate, 1, 1f / 40, 0f, 1f, 0, true, 3);
        Mix(e, output, 8, out l, out r);
        Check("40 voices at once (" + l + ")", About(l, center));
        for (int i = 0; i < 40; i++) Voice(e, CommandType.Stop, 10 + i, 1);

        Play(e, 2, 1, mono, Rate, 1, 1f, 0f, 2f, 0, false, 0);
        int blocks = 0;
        ended = false;
        while (!ended && blocks < 200)
        {
            Mix(e, output, 1, out l, out r);
            blocks++;
            while (CeramicAudioEngine.Poll(e, out ev)) if (ev.type == (int)EventType.VoiceEnded && ev.id == 2) ended = true;
        }
        double seconds = blocks * (double)Frames / Rate;
        Check("at twice the pitch a sound of one second lasts half of it (" + seconds + ")", ended && seconds > 0.48 && seconds < 0.53);

        HxMem.Free(mono);
        HxMem.Free(stereo);
        HxMem.Free(output);
        CeramicAudioEngine.Destroy(e);
    }

    // One thread mixes as fast as it can, the other one sends commands as
    // fast as it can, the way the main thread of an app does
    static void Stress(double seconds)
    {
        Engine* e = CeramicAudioEngine.Create(Rate);
        float* mono = Sine(Rate / 10, 1, 1000, 0.25f);
        bool running = true;
        bool badSample = false;
        long mixed = 0;

        Thread audio = new Thread(() =>
        {
            float* output = (float*)HxMem.Alloc(Frames * 2 * sizeof(float));
            while (Volatile.Read(ref running))
            {
                CeramicAudioEngine.MixInterleaved(e, output, Frames, 2);
                for (int i = 0; i < Frames * 2; i++)
                {
                    float v = output[i];
                    if (float.IsNaN(v) || float.IsInfinity(v) || Math.Abs(v) > 1000f) badSample = true;
                }
                mixed++;
            }
            HxMem.Free(output);
        });
        audio.Start();

        var random = new Random(1234);
        int[] generations = new int[Engine.VoiceCount];
        bool[] used = new bool[Engine.VoiceCount];
        var live = new Dictionary<int, IntPtr>();
        var retired = new List<(IntPtr arena, long blocks)>();
        int nextFilter = 1;
        long sent = 0, endedEvents = 0, staleEnded = 0, readyEvents = 0;
        var watch = System.Diagnostics.Stopwatch.StartNew();
        staging = true;

        while (watch.Elapsed.TotalSeconds < seconds)
        {
            for (int k = 0; k < 64; k++)
            {
                int slot = random.Next(Engine.VoiceCount);
                switch (random.Next(10))
                {
                    case 0:
                    case 1:
                        if (!used[slot])
                        {
                            generations[slot]++;
                            used[slot] = true;
                            Play(e, slot, generations[slot], mono, Rate / 10, 1, (float)random.NextDouble() * 0.1f, (float)random.NextDouble() * 2 - 1,
                                0.5f + (float)random.NextDouble(), 0, random.Next(4) == 0, random.Next(4));
                        }
                        break;
                    case 2:
                        if (used[slot]) { Voice(e, CommandType.Stop, slot, generations[slot]); used[slot] = false; }
                        break;
                    case 3: if (used[slot]) Voice(e, CommandType.SetVolume, slot, generations[slot], (float)random.NextDouble() * 0.1f); break;
                    case 4: if (used[slot]) Voice(e, CommandType.SetPan, slot, generations[slot], (float)random.NextDouble() * 2 - 1); break;
                    case 5: if (used[slot]) Voice(e, CommandType.SetPitch, slot, generations[slot], 0.5f + (float)random.NextDouble()); break;
                    case 6: if (used[slot]) Voice(e, CommandType.SetPosition, slot, generations[slot], 0, random.NextDouble() * 0.1); break;
                    case 7: if (used[slot]) Voice(e, random.Next(2) == 0 ? CommandType.Pause : CommandType.Resume, slot, generations[slot]); break;
                    case 8: BusVolume(e, random.Next(4), (float)random.NextDouble()); break;
                    case 9:
                        if (live.Count < 8 && random.Next(3) != 0)
                        {
                            HxArena* arena;
                            int id = nextFilter++;
                            int type = random.Next(3);
                            // (the first param of the tone filter is its level)
                            double[] values = type == 2 ? new double[] { 0.1 } : new double[] { 200 + random.NextDouble() * 5000, 1, 0.707 };
                            AddFilter(e, random.Next(4), id, type, values, out arena);
                            live[id] = (IntPtr)arena;
                        }
                        else if (live.Count > 0)
                        {
                            int id = 0;
                            foreach (var key in live.Keys) { id = key; break; }
                            for (int bus = 0; bus < 4; bus++) RemoveFilter(e, bus, id);
                            retired.Add((live[id], long.MaxValue));
                            live.Remove(id);
                        }
                        break;
                }
                sent++;
            }

            // The batch goes to the audio thread at once, and what was
            // retired in it is counted from now
            CeramicAudioEngine.Publish(e);
            long published = Volatile.Read(ref e->blocks);
            for (int i = 0; i < retired.Count; i++)
            {
                if (retired[i].blocks == long.MaxValue) retired[i] = (retired[i].arena, published);
            }

            AudioEvent ev;
            while (CeramicAudioEngine.Poll(e, out ev))
            {
                if (ev.type == (int)EventType.VoiceEnded)
                {
                    if (used[ev.id] && generations[ev.id] == ev.generation) { used[ev.id] = false; endedEvents++; }
                    else staleEnded++;
                }
                else if (ev.type == (int)EventType.FilterReady) readyEvents++;
            }

            // Freed two blocks after the audio thread was told to let go
            long now = Volatile.Read(ref e->blocks);
            for (int i = retired.Count - 1; i >= 0; i--)
            {
                if (retired[i].blocks != long.MaxValue && now >= retired[i].blocks + 2)
                {
                    HxArena.Destroy((HxArena*)retired[i].arena);
                    retired.RemoveAt(i);
                }
            }
            Thread.Yield();
        }

        Volatile.Write(ref running, false);
        audio.Join();
        staging = false;

        Console.WriteLine("stress: " + sent + " commands, " + mixed + " blocks, " + endedEvents + " sounds over, " + staleEnded + " ends of stopped sounds, " + readyEvents + " filters ready");
        Check("stress: no bad sample", !badSample);
        Check("stress: blocks were mixed while commands were sent", mixed > 100);
        Check("stress: sounds reached their end", endedEvents > 0);
        Check("stress: filters processed", readyEvents > 0);

        // Everything stopped: silence
        for (int slot = 0; slot < Engine.VoiceCount; slot++) if (used[slot]) Voice(e, CommandType.Stop, slot, generations[slot]);
        foreach (var id in live.Keys) for (int bus = 0; bus < 4; bus++) RemoveFilter(e, bus, id);
        for (int bus = 0; bus < 4; bus++) BusVolume(e, bus, 1f);
        float* final = (float*)HxMem.Alloc(Frames * 2 * sizeof(float));
        float l, r;
        Mix(e, final, 8, out l, out r);
        Mix(e, final, 8, out l, out r);
        Check("stress: silence once everything is stopped (" + l + ")", l == 0 && r == 0);
        int filtersLeft = 0;
        for (int bus = 0; bus < Engine.BusCount; bus++) filtersLeft += e->busses[bus].filterCount;
        Check("stress: no filter left on a bus (" + filtersLeft + ")", filtersLeft == 0);

        foreach (var arena in live.Values) HxArena.Destroy((HxArena*)arena);
        foreach (var item in retired) HxArena.Destroy((HxArena*)item.arena);
        HxMem.Free(final);
        HxMem.Free(mono);
        CeramicAudioEngine.Destroy(e);
    }

    // Commands staged together reach the audio thread together: sounds
    // played in the same frame start in the same block
    static void Together()
    {
        const int Count = 40;
        Engine* e = CeramicAudioEngine.Create(Rate);
        float* output = (float*)HxMem.Alloc(Frames * 2 * sizeof(float));
        float* mono = Sine(Rate, 1, 6000, 0.5f);
        float l, r;
        double center = 0.5 * Math.Sqrt(0.5);

        staging = true;
        for (int i = 0; i < Count / 2; i++) Play(e, i, 1, mono, Rate, 1, 1f / Count, 0f, 1f, 0, true, 1);
        Mix(e, output, 8, out l, out r);
        Check("together: staged commands are not applied before they are published (" + l + ")", l == 0 && r == 0);
        for (int i = Count / 2; i < Count; i++) Play(e, i, 1, mono, Rate, 1, 1f / Count, 0f, 1f, 0, true, 1);
        CeramicAudioEngine.Publish(e);
        Mix(e, output, 8, out l, out r);
        Check("together: " + Count + " sounds published together add up in phase (" + l + ")", About(l, center) && About(r, center));
        for (int i = 0; i < Count; i++) Voice(e, CommandType.Stop, i, 1);
        CeramicAudioEngine.Publish(e);
        Mix(e, output, 8, out l, out r);

        // Same with an audio thread that mixes as fast as it can while the
        // commands are staged one by one: after each block, either none of
        // the sounds plays or all of them do
        bool running = true;
        long partial = 0;
        long full = 0;
        Thread audio = new Thread(() =>
        {
            float* buffer = (float*)HxMem.Alloc(Frames * 2 * sizeof(float));
            while (Volatile.Read(ref running))
            {
                CeramicAudioEngine.MixInterleaved(e, buffer, Frames, 2);
                int active = 0;
                for (int i = 0; i < Count; i++) active += e->voices[i].active;
                if (active == Count) full++;
                else if (active != 0) partial++;
            }
            HxMem.Free(buffer);
        });
        audio.Start();
        int rounds = 0;
        for (int generation = 2; generation < 2002; generation++)
        {
            for (int i = 0; i < Count; i++)
            {
                Play(e, i, generation, mono, Rate, 1, 1f / Count, 0f, 1f, 0, true, 1);
                Thread.SpinWait(50);
            }
            CeramicAudioEngine.Publish(e);
            long from = Volatile.Read(ref e->blocks);
            while (Volatile.Read(ref e->blocks) < from + 3) Thread.Yield();
            for (int i = 0; i < Count; i++)
            {
                Voice(e, CommandType.Stop, i, generation);
                Thread.SpinWait(50);
            }
            CeramicAudioEngine.Publish(e);
            from = Volatile.Read(ref e->blocks);
            while (Volatile.Read(ref e->blocks) < from + 3) Thread.Yield();
            rounds++;
        }
        Volatile.Write(ref running, false);
        audio.Join();
        staging = false;
        Check("together: over " + rounds + " rounds with an audio thread running, the sounds were seen playing (" + full + " blocks)", full >= rounds);
        Check("together: never only a part of them (" + partial + " blocks)", partial == 0);

        HxMem.Free(output);
        HxMem.Free(mono);
        CeramicAudioEngine.Destroy(e);
    }

    static int Main(string[] args)
    {
        double seconds = args.Length > 0 ? double.Parse(args[0], System.Globalization.CultureInfo.InvariantCulture) : 5.0;
        Levels();
        Together();
        Stress(seconds);
        Console.WriteLine("engine: " + checks + " checks, " + failures + " failed");
        return failures == 0 ? 0 : 1;
    }
}
