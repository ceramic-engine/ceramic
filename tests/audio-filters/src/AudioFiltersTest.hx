package;

import ceramic.AudioFilter;
import ceramic.Entity;
import ceramic.Float32Array;
import ceramic.HighPassFilter;
import ceramic.LowPassFilter;
import ceramic.Sound;
import ceramic.SoundPlayer;

import TestFilters;

/**
 * State of one probe filter of the stress phase.
 */
class Probe {

    public var filter:ProbeFilter;

    public var id:Int;

    /** Bus the filter is attached to, -1 when detached */
    public var bus:Int = -1;

    /** Number of times the filter was added to a bus */
    public var gen:Int = 0;

    /** `ready` events received since the last add */
    public var readyCount:Int = 0;

    public var missingReadyReported:Bool = false;

    public var addedAt:Float = 0;

    public var readyAt:Float = 0;

    public var callsAtAdd:Int = 0;

    /** Time of the next add, remove or move */
    public var nextChange:Float = 0;

    /** When detached: time at which the call counter is sampled (-1: not checked) */
    public var quietAt:Float = -1;

    /** When detached: call counter sampled at `quietAt` (-1: not sampled yet) */
    public var quietCalls:Int = -1;

    /** Last values written to the filter */
    public var wA:Float = 1;

    public var wB:Float = 1;

    public var wC:Float = 2;

    public var wS:Float = 1;

    public var lastWriteAt:Float = 0;

    public var checkedSinceWrite:Bool = false;

    /** A batch of params was acquired on a previous frame and is still held */
    public var held:Bool = false;

    /** Added and removed all the time */
    public var fast:Bool = false;

    /** No param is written after that time, until the next add (so that what the worklet sees can be checked) */
    public var writesUntil:Float = 0;

    public function new() {}

}

/**
 * Functional checks, then a stress phase: while sounds play on three
 * buses, filters are added, removed and moved, their params are written
 * one by one and in batches, the main thread allocates and forces
 * garbage collections, and sounds start and stop. See `check.sh`.
 */
class AudioFiltersTest extends Entity {

    static inline final BUS_COUNT:Int = 3;

    static inline final PROBE_COUNT:Int = 40;

    /** The first probes are added and removed all the time, the others also stay long enough to be checked */
    static inline final FAST_PROBE_COUNT:Int = 16;

    /** Delay after which a removed filter must have stopped processing, in seconds */
    static inline final REMOVAL_DELAY:Float = 0.25;

    /** Delay after which `ready` must have fired, in seconds */
    static inline final READY_DELAY:Float = 2.0;

    /** Delay after which the worklet must see the last params written, in seconds */
    static inline final PARAMS_DELAY:Float = 0.4;

    static inline final PHASE_FUNCTIONAL:Int = 0;

    static inline final PHASE_STRESS:Int = 1;

    static inline final PHASE_DRAIN:Int = 2;

    static inline final PHASE_DONE:Int = 3;

    var phase:Int = PHASE_FUNCTIONAL;

    var failures:Int = 0;

    var failureCounts:Map<String,Int> = new Map();

    var standalone:Bool = #if ceramic_standalone_audio_worklets true #else false #end;

    var widen:Bool = #if ceramic_audio_filters_widen true #else false #end;

    var seconds:Float = 20;

    var crossFrameBatches:Bool = true;

    /** Sounds start and stop during the stress phase (`AUDIO_FILTERS_TEST_NO_SOUNDS=1` to keep the loops only) */
    var extraSounds:Bool = true;

    var seed:Int = 12345;

    var probes:Array<Probe> = [];

    var tones:Array<Sound> = [];

    var loops:Array<SoundPlayer> = [];

    /**
     * The busses of the test, by number: the master bus (0), which the
     * others play into, then one bus for each other number.
     */
    var buses:Array<ceramic.AudioBus> = [];

    var extras:Array<SoundPlayer> = [];

    var builtins:Array<AudioFilter> = [];

    var builtinsUntil:Array<Float> = [];

    var garbage:Array<Array<String>> = [];

    var garbageIndex:Int = 0;

    var stressStart:Float = 0;

    var stressEnd:Float = 0;

    var nextProgress:Float = 0;

    var nextMemory:Float = 0;

    var memory:Array<Float> = [];

    var memoryAt:Array<Float> = [];

    var blocksAtStart:Float = 0;

    var drainStart:Float = 0;

    var drainSampled:Bool = false;

    // Counters
    var frames:Int = 0;

    var adds:Int = 0;

    var removes:Int = 0;

    var moves:Int = 0;

    var removesRightAfterAdd:Int = 0;

    var singles:Int = 0;

    var batches:Int = 0;

    var heldBatches:Int = 0;

    var crossFrameHeld:Int = 0;

    var collections:Int = 0;

    var soundStarts:Int = 0;

    var soundStops:Int = 0;

    var builtinAdds:Int = 0;

    var readyEvents:Int = 0;

    var readyBeforeFirstBlock:Int = 0;

    var quietChecks:Int = 0;

    var paramChecks:Int = 0;

    var busFunctionChecks:Int = 0;

    public function new() {

        super();

        // Fail closed: nothing is played unless the null device is in use
        final muted = clay.soloud.SoloudAudioBackend.muted();
        out('mode=' + (standalone ? 'standalone' : 'legacy') + (widen ? ' widen' : '') + ' muted=' + muted + ' backend=' + backendString());
        if (!muted) {
            out('RESULT ABORT audio device is not the null device, nothing played');
            Sys.exit(3);
        }

        final envSeconds = Sys.getEnv('AUDIO_FILTERS_TEST_SECONDS');
        if (envSeconds != null && envSeconds != '') seconds = Std.parseFloat(envSeconds);
        final envSeed = Sys.getEnv('AUDIO_FILTERS_TEST_SEED');
        if (envSeed != null && envSeed != '') seed = Std.parseInt(envSeed);
        else seed = Std.int(Sys.time() * 1000) & 0x3fffffff;
        if (seed == 0) seed = 1;
        crossFrameBatches = Sys.getEnv('AUDIO_FILTERS_TEST_NO_CROSS_FRAME') != '1';
        extraSounds = Sys.getEnv('AUDIO_FILTERS_TEST_NO_SOUNDS') != '1';
        out('seconds=' + seconds + ' seed=' + seed + ' crossFrameBatches=' + crossFrameBatches + ' extraSounds=' + extraSounds);

        untyped __cpp__('{0}->setVisualizationEnable(true)', soloud());

        TestNative.startWatchdog(soloud(), 10.0, 3.0);

        app.onUpdate(this, update);

        if (Sys.getEnv('AUDIO_FILTERS_TEST_NO_FUNCTIONAL') == '1') {
            startStress();
        }
        else {
            new FunctionalChecks(this, startStress);
        }

    }

    public function soloud():soloud.Soloud {
        return @:privateAccess (cast clay.Clay.app.audio : clay.soloud.SoloudAudio).soloud;
    }

    function backendString():String {
        final s = soloud();
        return untyped __cpp__('::String({0}->getBackendString())', s);
    }

    function out(msg:String) {
        Sys.println('[audio-filters] ' + msg);
    }

    public function check(name:String, ok:Bool, detail:String) {
        if (!ok) failures++;
        out((ok ? 'PASS ' : 'FAIL ') + name + ' (' + detail + ')');
    }

    /** A failure of the stress phase: counted, and printed the first times only */
    function fail(name:String, detail:String) {
        failures++;
        final count = (failureCounts.exists(name) ? failureCounts.get(name) : 0) + 1;
        failureCounts.set(name, count);
        if (count <= 5) {
            out('FAIL ' + name + ' (' + detail + ') at ' + Math.round((now() - stressStart) * 1000) / 1000 + 's');
        }
    }

    inline function now():Float {
        return haxe.Timer.stamp();
    }

    /** Pseudo random number in [0, 1), from the seed of the run */
    function rnd():Float {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return ((seed >> 8) & 0xfffff) / 1048576.0;
    }

    inline function rndInt(max:Int):Int {
        return Std.int(rnd() * max);
    }

    /** A value that 32 bit floats hold exactly, never 0 */
    inline function value():Float {
        return 1.0 + rndInt(1000000);
    }

/// Stress phase

    function startStress() {

        // Short tones, one per bus, at different pitches
        final rate = 44100;
        final samples = 11025;
        buses.push(app.audio.master);
        for (bus in 1...BUS_COUNT) {
            final created = app.audio.createBus('stress' + bus);
            if (created.index != bus) {
                fail('a new bus did not get the expected number', 'bus=' + bus + ' number=' + created.index);
            }
            buses.push(created);
        }
        for (bus in 0...BUS_COUNT) {
            final buffer = new Float32Array(samples * 2);
            final frequency = 220.0 * (bus + 1);
            for (i in 0...samples) {
                final v:Float = 0.25 * Math.sin(2.0 * Math.PI * frequency * i / rate);
                buffer[i * 2] = v;
                buffer[i * 2 + 1] = v;
            }
            tones.push(Sound.fromSamplesBuffer(buffer, samples, 2, rate, true));
            loops.push(tones[bus].play(0, true, 0.5, 0, 1, buses[bus]));
        }

        for (i in 0...PROBE_COUNT) {
            final probe = new Probe();
            probe.filter = new ProbeFilter();
            probe.id = probe.filter.filterId;
            if (probe.id >= TestNative.SLOTS) {
                throw 'Too many filters created before the probes';
            }
            probe.filter.acquireParams();
            probe.filter.a = probe.wA;
            probe.filter.b = probe.wB;
            probe.filter.c = probe.wC;
            probe.filter.releaseParams();
            probe.filter.single = probe.wS;
            probe.filter.onReady(this, bus -> probeReady(probe, bus.index));
            probe.fast = i < FAST_PROBE_COUNT;
            probes.push(probe);
        }

        final t = now();
        for (probe in probes) {
            probe.nextChange = t + rnd() * 0.5;
        }

        stressStart = t;
        stressEnd = t + seconds;
        nextProgress = t + 5.0;
        nextMemory = t;
        blocksAtStart = TestNative.blocks();
        TestNative.resetWorstBlockGap();
        phase = PHASE_STRESS;
        out('stress phase starts');

    }

    function probeReady(probe:Probe, bus:Int) {

        readyEvents++;
        if (probe.bus == -1) {
            fail('ready fired for a filter that is not attached', 'filter=' + probe.id + ' bus=' + bus + ' add=' + probe.gen);
        }
        else if (bus != probe.bus) {
            fail('ready fired for another bus', 'filter=' + probe.id + ' bus=' + bus + ' attached to=' + probe.bus + ' add=' + probe.gen);
        }
        else {
            probe.readyCount++;
            probe.readyAt = now();
            if (probe.readyCount > 1) {
                fail('ready fired more than once for one add', 'filter=' + probe.id + ' bus=' + bus + ' add=' + probe.gen + ' count=' + probe.readyCount);
            }
            if (TestNative.calls(probe.id) == probe.callsAtAdd) {
                // Told ready before its worklet processed a block. The hxcpp
                // host notifies when the worklet joins the list, right
                // before its first block: only counted there.
                readyBeforeFirstBlock++;
                if (standalone) {
                    fail('ready fired before the worklet processed a block', 'filter=' + probe.id + ' bus=' + bus + ' add=' + probe.gen);
                }
            }
        }

    }

    function addProbe(probe:Probe, bus:Int, t:Float, moved:Bool) {

        probe.gen++;
        probe.readyCount = 0;
        probe.missingReadyReported = false;
        probe.callsAtAdd = TestNative.calls(probe.id);
        probe.quietAt = -1;
        probe.quietCalls = -1;
        probe.bus = bus;
        probe.checkedSinceWrite = false;
        probe.writesUntil = 1e30;
        buses[bus].addFilter(probe.filter);
        probe.addedAt = now();
        if (moved) moves++;
        else adds++;

        final r = rnd();
        if (r < 0.2) {
            // Removed right after the add, before `ready` can fire
            removesRightAfterAdd++;
            removeProbe(probe);
        }
        else if (r < 0.45 || probe.fast) {
            // Removed within a few frames
            probe.nextChange = probe.addedAt + rnd() * 0.06;
        }
        else {
            // Long enough for `ready` and for the params to be checked:
            // they are written for a while, then left alone
            probe.writesUntil = probe.addedAt + 0.1 + rnd() * 0.5;
            probe.nextChange = probe.writesUntil + PARAMS_DELAY + 0.2 + rnd() * 1.5;
        }

    }

    function removeProbe(probe:Probe) {

        if (probe.filter.bus != null) probe.filter.bus.removeFilter(probe.filter);
        removes++;
        probe.bus = -1;
        final t = now();
        if (rnd() < 0.5 || probe.fast) {
            // Added again at once
            probe.quietAt = -1;
            probe.nextChange = t + rnd() * 0.04;
        }
        else {
            // Kept detached: its worklet must stop processing
            probe.quietAt = t + REMOVAL_DELAY;
            probe.nextChange = probe.quietAt + 0.3 + rnd() * 0.6;
        }
        probe.quietCalls = -1;
        probe.writesUntil = 1e30;

    }

    function writeParams(probe:Probe, t:Float) {

        final filter = probe.filter;

        if (probe.held) {
            // Second half of a batch acquired on the previous frame
            probe.wB = value();
            probe.wC = probe.wA + probe.wB;
            filter.b = probe.wB;
            filter.c = probe.wC;
            filter.releaseParams();
            probe.held = false;
            probe.lastWriteAt = now();
            probe.checkedSinceWrite = false;
            return;
        }

        final r = rnd();
        if (r < 0.25) {
            // One by one, in a burst
            final n = 1 + rndInt(16);
            for (k in 0...n) {
                probe.wS = value();
                filter.single = probe.wS;
            }
            singles += n;
        }
        else if (r < 0.45) {
            // A batch
            probe.wA = value();
            probe.wB = value();
            probe.wC = probe.wA + probe.wB;
            filter.acquireParams();
            filter.a = probe.wA;
            filter.b = probe.wB;
            filter.c = probe.wC;
            filter.releaseParams();
            batches++;
        }
        else if (r < 0.47) {
            // A batch held for a few milliseconds
            probe.wA = value();
            probe.wB = value();
            probe.wC = probe.wA + probe.wB;
            filter.acquireParams();
            filter.a = probe.wA;
            TestNative.busyWait(0.002 + rnd() * 0.003);
            filter.b = probe.wB;
            filter.c = probe.wC;
            filter.releaseParams();
            heldBatches++;
        }
        else if (r < 0.48 && crossFrameBatches) {
            // A batch held until the next frame
            probe.wA = value();
            filter.acquireParams();
            filter.a = probe.wA;
            probe.held = true;
            crossFrameHeld++;
            return;
        }
        else {
            return;
        }
        probe.lastWriteAt = now();
        probe.checkedSinceWrite = false;

    }

    function stepProbe(probe:Probe, t:Float) {

        if (probe.held || (t < probe.writesUntil && rnd() < 0.5)) {
            writeParams(probe, t);
        }

        if (probe.bus == -1) {

            if (probe.quietAt >= 0 && probe.quietCalls == -1 && t >= probe.quietAt) {
                probe.quietCalls = TestNative.calls(probe.id);
            }
            if (t >= probe.nextChange && !probe.held) {
                if (probe.quietCalls != -1) {
                    quietChecks++;
                    final calls = TestNative.calls(probe.id);
                    if (calls != probe.quietCalls) {
                        fail('a removed filter still processes', 'filter=' + probe.id + ' blocks processed after the delay=' + (calls - probe.quietCalls));
                    }
                }
                addProbe(probe, rndInt(BUS_COUNT), t, false);
            }

        }
        else {

            if (probe.readyCount == 0 && !probe.missingReadyReported && t - probe.addedAt > READY_DELAY) {
                probe.missingReadyReported = true;
                fail('ready never fired', 'filter=' + probe.id + ' bus=' + probe.bus + ' add=' + probe.gen + ' blocks processed since the add=' + (TestNative.calls(probe.id) - probe.callsAtAdd));
            }

            if (probe.readyCount > 0 && !probe.checkedSinceWrite && !probe.held) {
                var since = probe.lastWriteAt;
                if (probe.readyAt > since) since = probe.readyAt;
                if (t - since > PARAMS_DELAY) {
                    probe.checkedSinceWrite = true;
                    paramChecks++;
                    final sA = TestNative.seenA(probe.id);
                    final sB = TestNative.seenB(probe.id);
                    final sC = TestNative.seenC(probe.id);
                    final sS = TestNative.seenSingle(probe.id);
                    if (sA != probe.wA || sB != probe.wB || sC != probe.wC || sS != probe.wS) {
                        fail('the worklet does not see the last params written', 'filter=' + probe.id + ' bus=' + probe.bus + ' written=' + probe.wA + ',' + probe.wB + ',' + probe.wC + ',' + probe.wS + ' seen=' + sA + ',' + sB + ',' + sC + ',' + sS);
                    }
                    final seenBus = TestNative.bus(probe.id);
                    if (seenBus != probe.bus) {
                        fail('the worklet reports another bus', 'filter=' + probe.id + ' attached to=' + probe.bus + ' reported=' + seenBus);
                    }
                }
            }

            if (t >= probe.nextChange && !probe.held) {
                if (rnd() < 0.25) {
                    // Moved to another bus without being removed first
                    final other = (probe.bus + 1 + rndInt(BUS_COUNT - 1)) % BUS_COUNT;
                    addProbe(probe, other, t, true);
                }
                else {
                    removeProbe(probe);
                }
            }

        }

    }

    function stepSounds(t:Float) {

        if (rnd() < 0.2 && extras.length < 8) {
            final bus = rndInt(BUS_COUNT);
            extras.push(tones[rndInt(BUS_COUNT)].play(0, rnd() < 0.5, 0.25, 0, 1, buses[bus]));
            soundStarts++;
        }
        if (extras.length > 0 && rnd() < 0.2) {
            final player = extras.shift();
            player.stop();
            soundStops++;
        }

    }

    function stepBuiltins(t:Float) {

        if (rnd() < 0.15 && builtins.length < 6) {
            var filter:AudioFilter;
            if (rnd() < 0.5) {
                final lowPass = new LowPassFilter();
                lowPass.cutoffFrequency = 200.0 + rnd() * 8000.0;
                filter = lowPass;
            }
            else {
                final highPass = new HighPassFilter();
                highPass.cutoffFrequency = 20.0 + rnd() * 2000.0;
                filter = highPass;
            }
            buses[rndInt(BUS_COUNT)].addFilter(filter);
            builtins.push(filter);
            builtinsUntil.push(t + rnd() * 0.5);
            builtinAdds++;
        }
        if (builtins.length > 0 && t >= builtinsUntil[0]) {
            final filter = builtins.shift();
            builtinsUntil.shift();
            if (rnd() < 0.5) {
                if (filter.bus != null) filter.bus.removeFilter(filter);
            }
            // Destroying an attached filter removes it
            filter.destroy();
        }

    }

    function allocate() {

        // Steady garbage, part of it kept for a while
        final chunk:Array<String> = [];
        for (i in 0...64) {
            chunk.push('garbage ' + frames + ' ' + i);
        }
        if (garbage.length < 512) {
            garbage.push(chunk);
        }
        else {
            garbage[garbageIndex] = chunk;
            garbageIndex = (garbageIndex + 1) % garbage.length;
        }

    }

    function liveWorklets():Int {

        #if ceramic_standalone_audio_worklets
        return backend.AudioWorklets.liveWorklets();
        #else
        var total = 0;
        final byBus = @:privateAccess ceramic.AudioFilters.workletsByBus;
        for (i in 0...byBus.length) {
            if (byBus[i] != null) total += byBus[i].length;
        }
        total += @:privateAccess ceramic.AudioFilters.pendingWorklets.length;
        return total;
        #end

    }

    function pendingReclaim():Int {

        #if ceramic_standalone_audio_worklets
        return backend.AudioWorklets.pendingReclaim();
        #else
        return @:privateAccess ceramic.AudioFilters.toRemoveWorklets.length;
        #end

    }

    /**
     * Standalone mode: the audio engine has our filter function on a bus
     * exactly while that bus has filters.
     */
    function checkBusFilterFunctions() {

        #if ceramic_standalone_audio_worklets
        for (bus in 0...BUS_COUNT) {
            final expected = buses[bus].filters.length > 0;
            final actual = backend.AudioWorklets.clayBusReady(bus) != 0;
            busFunctionChecks++;
            if (expected != actual) {
                fail('the filter function of a bus does not follow its filters', 'bus=' + bus + ' filters=' + buses[bus].filters.length + ' function on the bus=' + actual);
            }
        }
        #end

    }

    function megabytes(bytes:Float):Float {
        return Math.round(bytes / 1048576.0 * 10) / 10;
    }

    function update(delta:Float) {

        TestNative.beat();

        if (phase == PHASE_STRESS) {

            final t = now();
            frames++;

            allocate();
            if (frames % 20 == 0) {
                cpp.vm.Gc.run(true);
                collections++;
            }

            if (extraSounds) stepSounds(t);
            stepBuiltins(t);
            for (probe in probes) {
                stepProbe(probe, t);
            }

            if (frames % 7 == 0) {
                checkBusFilterFunctions();
            }

            if (t >= nextMemory) {
                nextMemory = t + 2.0;
                memory.push(TestNative.footprint());
                memoryAt.push(t - stressStart);
            }

            if (t >= nextProgress) {
                nextProgress = t + 5.0;
                out('progress t=' + Math.round(t - stressStart) + 's frames=' + frames + ' adds=' + adds + ' removes=' + removes + ' moves=' + moves
                    + ' ready=' + readyEvents + ' paramWrites=' + (singles + batches + heldBatches + crossFrameHeld) + ' collections=' + collections
                    + ' blocks=' + (TestNative.blocks() - blocksAtStart) + ' probeCalls=' + TestNative.totalCalls()
                    + ' live=' + liveWorklets() + ' pendingReclaim=' + pendingReclaim()
                    + ' footprint=' + megabytes(TestNative.footprint()) + 'MB failures=' + failures);
            }

            if (t >= stressEnd) {
                startDrain();
            }

        }
        else if (phase == PHASE_DRAIN) {

            final t = now();
            if (!drainSampled && t - drainStart >= 0.5) {
                drainSampled = true;
                for (probe in probes) {
                    probe.quietCalls = TestNative.calls(probe.id);
                }
            }
            if (drainSampled && t - drainStart >= 1.2) {
                finish();
            }

        }

    }

    function startDrain() {

        phase = PHASE_DRAIN;

        for (probe in probes) {
            if (probe.held) {
                probe.filter.releaseParams();
                probe.held = false;
            }
        }
        while (builtins.length > 0) {
            builtins.shift().destroy();
        }
        // Everything else is removed at once, bus by bus
        for (bus in 0...BUS_COUNT) {
            buses[bus].clearFilters();
        }
        for (probe in probes) {
            if (probe.bus != -1) {
                if (probe.filter.bus != null) {
                    fail('clearFilters left a filter attached', 'filter=' + probe.id);
                }
                probe.bus = -1;
            }
        }
        while (extras.length > 0) {
            extras.shift().stop();
        }
        drainStart = now();
        out('stress phase ends, every filter removed');

    }

    function finish() {

        phase = PHASE_DONE;

        final duration = drainStart - stressStart;
        final blocks = TestNative.blocks() - blocksAtStart;

        var torn = 0;
        var zero = 0;
        var late = 0;
        var instances = 0;
        var gens = 0;
        for (probe in probes) {
            torn += TestNative.torn(probe.id);
            zero += TestNative.zero(probe.id);
            if (TestNative.calls(probe.id) != probe.quietCalls) late++;
            final probeInstances = TestNative.instances(probe.id);
            final probeSwitches = TestNative.switches(probe.id);
            instances += probeInstances;
            gens += probe.gen;
            if (probeInstances > probe.gen) {
                fail('more worklet instances processed than adds', 'filter=' + probe.id + ' instances=' + probeInstances + ' adds=' + probe.gen);
            }
            if (probeSwitches != probeInstances) {
                fail('two worklet instances of one filter processed in turns', 'filter=' + probe.id + ' instances=' + probeInstances + ' switches=' + probeSwitches);
            }
        }

        check('no block saw half of a batch of params', torn == 0, 'blocks with c != a + b: ' + torn);
        check('no block saw params that were not set yet', zero == 0, 'blocks with single == 0: ' + zero);
        check('no probe processes once every filter is removed', late == 0, 'probes still processing: ' + late);

        checkBusFilterFunctions();

        final live = liveWorklets();
        final pending = pendingReclaim();
        check('no worklet left once every filter is removed', live == 0 && pending == 0, 'live=' + live + ' waiting to be freed=' + pending);

        // Memory: the first quarter of the run is left out (pools and heap still growing)
        var firstIndex = Std.int(memory.length / 4);
        var growth:Float = 0;
        var peak:Float = 0;
        for (m in memory) if (m > peak) peak = m;
        final end = TestNative.footprint();
        if (memory.length >= 8) {
            growth = end - memory[firstIndex];
            final limit = 24.0 * 1048576.0;
            if (standalone) {
                check('memory does not grow', growth < limit, 'footprint at ' + Math.round(memoryAt[firstIndex]) + 's=' + megabytes(memory[firstIndex]) + 'MB end=' + megabytes(end) + 'MB growth=' + megabytes(growth) + 'MB');
            }
        }

        for (loop in loops) loop.stop();

        out('stats mode=' + (standalone ? 'standalone' : 'legacy') + (widen ? ' widen' : '') + ' duration=' + Math.round(duration * 10) / 10 + 's frames=' + frames
            + ' adds=' + adds + ' moves=' + moves + ' removes=' + removes + ' removesRightAfterAdd=' + removesRightAfterAdd
            + ' builtinAdds=' + builtinAdds + ' readyEvents=' + readyEvents + ' readyBeforeFirstBlock=' + readyBeforeFirstBlock
            + ' paramSingles=' + singles + ' paramBatches=' + batches + ' heldBatches=' + heldBatches + ' crossFrameBatches=' + crossFrameHeld
            + ' paramChecks=' + paramChecks + ' quietChecks=' + quietChecks + ' busFunctionChecks=' + busFunctionChecks
            + ' collections=' + collections + ' soundStarts=' + soundStarts + ' soundStops=' + soundStops);
        out('stats blocks=' + blocks + ' blocksPerSecond=' + Math.round(blocks / duration * 10) / 10 + ' worstBlockGapMs=' + TestNative.worstBlockGapMs()
            + ' probeCalls=' + TestNative.totalCalls() + ' workletInstances=' + instances + ' probeAdds=' + gens);
        #if ceramic_standalone_audio_worklets
        var busBlocks = '';
        for (bus in 0...BUS_COUNT) {
            busBlocks += (bus > 0 ? ',' : '') + backend.AudioWorklets.busBlocks(bus);
        }
        out('stats blocks processed by the worklet library on each bus (only while the bus has filters)=' + busBlocks
            + ' frees delayed because the audio thread was inside a block=' + backend.AudioWorklets.deferredReclaims()
            + ' param updates left for the next block=' + backend.AudioWorklets.paramRetries());
        #end
        out('stats footprintStartMB=' + (memory.length > 0 ? megabytes(memory[0]) : 0) + ' footprintQuarterMB=' + (memory.length > 0 ? megabytes(memory[firstIndex]) : 0)
            + ' footprintPeakMB=' + megabytes(peak) + ' footprintEndMB=' + megabytes(end) + ' residentEndMB=' + megabytes(TestNative.resident()));

        for (name => count in failureCounts) {
            out('failed ' + count + ' times: ' + name);
        }

        TestNative.stopWatchdog();

        if (failures == 0) {
            out('RESULT PASS');
            app.quit();
        }
        else {
            out('RESULT FAIL failures=' + failures);
            Sys.exit(1);
        }

    }

}
