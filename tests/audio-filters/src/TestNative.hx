package;

/**
 * Native side of the test, plain C++ outside of the hxcpp runtime:
 *
 * - the table the probe worklets report to (`audio_filters_test_report`,
 *   called from the audio thread: atomics only);
 * - a watchdog thread that is not attached to the hxcpp runtime, so it
 *   keeps running whatever the main thread, the audio thread and the
 *   garbage collector do. It ends the process with a message when the
 *   main thread stops updating or when the audio engine stops mixing;
 * - the memory used by the process.
 */
@:cppFileCode('
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <thread>
#ifdef _WIN32
#include <process.h>
#define getpid _getpid
#else
#include <unistd.h>
#endif
#ifdef __APPLE__
#include <mach/mach.h>
#endif
#include "soloud.h"

#define AFT_SLOTS 1024

struct AftSlot {
    std::atomic<int> calls{0};
    std::atomic<int> instances{0};
    std::atomic<int> lastInstance{0};
    std::atomic<int> switches{0};
    std::atomic<int> bus{-1};
    std::atomic<int> torn{0};
    std::atomic<int> zero{0};
    std::atomic<double> a{0.0};
    std::atomic<double> b{0.0};
    std::atomic<double> c{0.0};
    std::atomic<double> single{0.0};
};

static AftSlot aft_slots[AFT_SLOTS];
static std::atomic<int> aft_nextInstance{1};
static std::atomic<long long> aft_totalCalls{0};

// Called by the probe worklets, from the audio thread
void audio_filters_test_report(int filterId, int bus, int* instance, int calls, double a, double b, double c, double single) {
    aft_totalCalls.fetch_add(1);
    if (filterId < 0 || filterId >= AFT_SLOTS) return;
    AftSlot& slot = aft_slots[filterId];
    if (*instance == 0) {
        *instance = aft_nextInstance.fetch_add(1);
        slot.instances.fetch_add(1);
    }
    if (slot.lastInstance.exchange(*instance) != *instance) {
        slot.switches.fetch_add(1);
    }
    slot.bus.store(bus);
    if (c != a + b) slot.torn.fetch_add(1);
    if (single == 0.0) slot.zero.fetch_add(1);
    slot.a.store(a);
    slot.b.store(b);
    slot.c.store(c);
    slot.single.store(single);
    slot.calls.fetch_add(1);
    (void)calls;
}

static std::atomic<long long> aft_mainBeat{0};
static std::atomic<int> aft_watchdogRun{0};
static std::atomic<long long> aft_blocks{0};
static std::atomic<long long> aft_worstGapMicros{0};
static std::thread* aft_watchdogThread = nullptr;

static long long aft_nowMicros() {
    return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

// The engine advances its stream time once per mixed block, on the audio
// thread and without synchronization: this read only looks for a change
#if defined(__clang__) || defined(__GNUC__)
__attribute__((no_sanitize("thread")))
#endif
static double aft_streamTime(SoLoud::Soloud* soloud) {
    return soloud->mStreamTime;
}

static void aft_die(const char* what, double seconds, int code) {
    fprintf(stdout, "[audio-filters] WATCHDOG %s for %.1f s, the test fails (pid %d)\\n", what, seconds, (int)getpid());
    fflush(stdout);
    // Time for the script that runs the test to sample the stacks
    std::this_thread::sleep_for(std::chrono::seconds(8));
    fprintf(stdout, "[audio-filters] RESULT FAIL watchdog\\n");
    fflush(stdout);
    _exit(code);
}

static void aft_watchdog(SoLoud::Soloud* soloud, double mainLimit, double audioLimit) {
    long long lastBeat = aft_mainBeat.load();
    long long lastBeatAt = aft_nowMicros();
    double lastStream = aft_streamTime(soloud);
    long long lastStreamAt = lastBeatAt;
    while (aft_watchdogRun.load() != 0) {
        std::this_thread::sleep_for(std::chrono::microseconds(500));
        long long now = aft_nowMicros();
        long long beat = aft_mainBeat.load();
        if (beat != lastBeat) {
            lastBeat = beat;
            lastBeatAt = now;
        }
        else if ((now - lastBeatAt) > (long long)(mainLimit * 1000000.0)) {
            aft_die("main thread stalled: no update", (now - lastBeatAt) / 1000000.0, 4);
        }
        double stream = aft_streamTime(soloud);
        if (stream != lastStream) {
            long long gap = now - lastStreamAt;
            if (gap > aft_worstGapMicros.load()) aft_worstGapMicros.store(gap);
            lastStream = stream;
            lastStreamAt = now;
            aft_blocks.fetch_add(1);
        }
        else if ((now - lastStreamAt) > (long long)(audioLimit * 1000000.0)) {
            aft_die("audio thread stalled: no block mixed", (now - lastStreamAt) / 1000000.0, 5);
        }
    }
}

static void aft_startWatchdog(SoLoud::Soloud* soloud, double mainLimit, double audioLimit) {
    if (aft_watchdogThread != nullptr) return;
    aft_watchdogRun.store(1);
    aft_watchdogThread = new std::thread(aft_watchdog, soloud, mainLimit, audioLimit);
}

static void aft_stopWatchdog() {
    if (aft_watchdogThread == nullptr) return;
    aft_watchdogRun.store(0);
    aft_watchdogThread->join();
    delete aft_watchdogThread;
    aft_watchdogThread = nullptr;
}

static double aft_footprint() {
#ifdef __APPLE__
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS) {
        return (double)info.phys_footprint;
    }
#endif
    return 0.0;
}

static double aft_resident() {
#ifdef __APPLE__
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) == KERN_SUCCESS) {
        return (double)info.resident_size;
    }
#endif
    return 0.0;
}

static void aft_busyWait(double seconds) {
    long long end = aft_nowMicros() + (long long)(seconds * 1000000.0);
    while (aft_nowMicros() < end) {}
}
')
class TestNative {

    public static inline final SLOTS:Int = 1024;

    /** Number of `process` calls reported by the worklets of a filter */
    public static function calls(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].calls.load()', filterId);
    }

    /** Number of worklet instances that reported for a filter */
    public static function instances(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].instances.load()', filterId);
    }

    /** Number of times the reporting instance of a filter changed */
    public static function switches(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].switches.load()', filterId);
    }

    /** Bus of the last report of a filter */
    public static function bus(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].bus.load()', filterId);
    }

    /** Blocks that saw `c != a + b` */
    public static function torn(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].torn.load()', filterId);
    }

    /** Blocks that saw `single == 0` */
    public static function zero(filterId:Int):Int {
        return untyped __cpp__('aft_slots[{0}].zero.load()', filterId);
    }

    public static function seenA(filterId:Int):Float {
        return untyped __cpp__('aft_slots[{0}].a.load()', filterId);
    }

    public static function seenB(filterId:Int):Float {
        return untyped __cpp__('aft_slots[{0}].b.load()', filterId);
    }

    public static function seenC(filterId:Int):Float {
        return untyped __cpp__('aft_slots[{0}].c.load()', filterId);
    }

    public static function seenSingle(filterId:Int):Float {
        return untyped __cpp__('aft_slots[{0}].single.load()', filterId);
    }

    /** `process` calls reported by all probe worklets */
    public static function totalCalls():Float {
        return untyped __cpp__('(double)aft_totalCalls.load()');
    }

    /** Tells the watchdog the main thread is alive */
    public static function beat():Void {
        untyped __cpp__('aft_mainBeat.fetch_add(1)');
    }

    @:unreflective public static function startWatchdog(soloud:soloud.Soloud, mainLimit:Float, audioLimit:Float):Void {
        untyped __cpp__('aft_startWatchdog((SoLoud::Soloud*){0}, {1}, {2})', soloud, mainLimit, audioLimit);
    }

    public static function stopWatchdog():Void {
        untyped __cpp__('aft_stopWatchdog()');
    }

    /** Blocks mixed by the audio engine, as seen by the watchdog */
    public static function blocks():Float {
        return untyped __cpp__('(double)aft_blocks.load()');
    }

    /** Longest time between two mixed blocks, in milliseconds, as seen by the watchdog */
    public static function worstBlockGapMs():Float {
        return untyped __cpp__('((double)aft_worstGapMicros.load() / 1000.0)');
    }

    public static function resetWorstBlockGap():Void {
        untyped __cpp__('aft_worstGapMicros.store(0)');
    }

    /** Physical footprint of the process in bytes (0 if unknown) */
    public static function footprint():Float {
        return untyped __cpp__('aft_footprint()');
    }

    /** Resident size of the process in bytes (0 if unknown) */
    public static function resident():Float {
        return untyped __cpp__('aft_resident()');
    }

    /** Keeps the calling thread busy without any allocation or blocking call */
    public static function busyWait(seconds:Float):Void {
        untyped __cpp__('aft_busyWait({0})', seconds);
    }

}
