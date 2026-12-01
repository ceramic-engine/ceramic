#ifndef AUDIO_WORKLETS_H
#define AUDIO_WORKLETS_H

/*
 * audio_worklets: standalone audio worklet processing library.
 *
 * Pure C ABI over the audio worklet code transpiled from haxe by
 * reflaxe.CPP. This library is self-contained plain C++ (no hxcpp, no
 * haxe runtime, no GC): it can be embedded in any host, for instance a
 * hxcpp app (through the linc_audio_worklets bindings), a native plugin
 * of another engine, or any other C/C++ project.
 *
 * Threading contract:
 * - Every function is called from one single thread, the control thread
 *   (the main thread of the host), except audio_worklets_process_bus()
 *   and the audio_worklets_clay_*() callbacks, see below.
 * - audio_worklets_process_bus() is called from the audio thread. For a
 *   given bus it is never called by two threads at the same time.
 * - The audio thread takes no lock, never waits and never allocates or
 *   frees memory in this library: the control thread builds and frees
 *   everything, and hands data over through atomics (the design is
 *   described at the top of audio_worklets.cpp).
 *
 * Bus indices must be in the [0, 31] range.
 */

#ifdef __cplusplus
extern "C" {
#endif

/* Initializes the library and registers the generated worklet factory.
 * Call once before any other function. */
void audio_worklets_init(void);

/* Creates a worklet of the given class (fully qualified haxe class name,
 * e.g. "ceramic.LowPassFilterWorklet") and makes it process the given bus,
 * after the worklets already on that bus. `values` (may be NULL) holds the
 * `count` first parameter values the worklet starts with: its first block
 * already sees them. Returns 1 on success, 0 if the class name is unknown. */
int audio_worklets_add_bus_filter(int bus, int filterId, const char* workletClass,
                                  const double* values, int count);

/* Removes the worklet associated with the given filter. The audio thread
 * may still finish the block it is processing with it; the worklet is
 * freed, from the control thread, once the audio thread is past it. */
void audio_worklets_destroy_bus_filter(int bus, int filterId);

/* Updates the worklet parameter values of the given filter. The values are
 * copied. The audio thread takes them at the start of a block, all of them
 * from the same call: a block never sees half of an update. */
void audio_worklets_set_params(int bus, int filterId, const double* values, int count);

/* Returns 1 once the worklet of the given filter has processed a block
 * (i.e. it is effectively processing audio), 0 otherwise. */
int audio_worklets_filter_ready(int bus, int filterId);

/* Frees the worklets and worklet lists that were removed while the audio
 * thread was using them, if it is past them now. Cheap when there is
 * nothing to free. To call regularly from the control thread (the other
 * control functions also do it). */
void audio_worklets_collect(void);

/* Processes one audio chunk through all the worklets of the given bus.
 * `buffer` contains planar float32 samples (one full channel block after
 * another, NOT interleaved), modified in place.
 * Call from the audio thread. */
void audio_worklets_process_bus(int bus, float* buffer, unsigned int samples,
                                unsigned int channels, float sampleRate, double time);

/* Number of blocks processed on the given bus since the start (it wraps
 * around). Can be called from any thread. */
unsigned int audio_worklets_bus_blocks(int bus);

/* The highest level that left the filters of a bus since this was last
 * called, before the volume of the bus. Can be called from any thread. */
float audio_worklets_bus_peak(int bus);

/* Number of worklets currently attached to a bus (statistics, for tests). */
int audio_worklets_live_worklets(void);

/* Number of removed worklets and worklet lists that are not freed yet
 * (statistics, for tests). */
int audio_worklets_pending_reclaim(void);

/* Number of times, since the start, a removed worklet or worklet list
 * could not be freed at once because the audio thread was inside a block
 * of its bus (statistics, for tests). */
unsigned int audio_worklets_deferred_reclaims(void);

/* Number of times, since the start, the audio thread left an update of
 * params for the next block because the control thread was writing it
 * (statistics, for tests). Can be called from any thread. */
unsigned int audio_worklets_param_retries(void);

/* --- Host integration helpers (optional) ---------------------------------
 * Ready-tracking + callbacks matching the soloud bus filter contract used
 * by the clay host: these can be handed directly to the audio engine so
 * that the audio thread never runs anything but this library. */

/* Called by the audio engine when a bus filter instance is (de)activated
 * (from any thread). */
void audio_worklets_clay_create(int busIndex, int instanceId);
void audio_worklets_clay_destroy(int busIndex, int instanceId);

/* Audio-thread processing callback (planar float32 buffer). */
void audio_worklets_clay_process(int busIndex, int instanceId, float* aBuffer,
                                 unsigned int aSamples, unsigned int aChannels,
                                 float aSamplerate, double time);

/* Returns 1 while the audio engine has a filter instance on the bus. */
int audio_worklets_clay_bus_ready(int busIndex);

#ifdef __cplusplus
}
#endif

#endif /* AUDIO_WORKLETS_H */
