#include "audio_worklets.h"

/*
 * The C ABI of the audio_worklets library for a project that has no audio
 * worklet at all: nothing was transpiled, so there is nothing to create
 * and nothing to process. Every function does nothing.
 *
 * The clay build tools pick this file instead of audio_worklets.cpp in that
 * case (see `audio_worklets_glue.cpp`, generated next to the transpiled
 * sources). An audio filter cannot exist without its worklet class, so no
 * filter can be added in such a project: audio_worklets_add_bus_filter()
 * is not reached, and answers that the class is unknown if it is.
 */

extern "C" {

void audio_worklets_init(void) {}

int audio_worklets_add_bus_filter(int bus, int filterId, const char* workletClass,
                                  const double* values, int count) {
    (void)bus; (void)filterId; (void)workletClass; (void)values; (void)count;
    return 0;
}

void audio_worklets_destroy_bus_filter(int bus, int filterId) {
    (void)bus; (void)filterId;
}

void audio_worklets_set_params(int bus, int filterId, const double* values, int count) {
    (void)bus; (void)filterId; (void)values; (void)count;
}

int audio_worklets_filter_ready(int bus, int filterId) {
    (void)bus; (void)filterId;
    return 0;
}

void audio_worklets_collect(void) {}

void audio_worklets_process_bus(int bus, float* buffer, unsigned int samples,
                                unsigned int channels, float sampleRate, double time) {
    (void)bus; (void)buffer; (void)samples; (void)channels; (void)sampleRate; (void)time;
}

unsigned int audio_worklets_bus_blocks(int bus) {
    (void)bus;
    return 0;
}

float audio_worklets_bus_peak(int bus) {
    (void)bus;
    return 0;
}

int audio_worklets_live_worklets(void) {
    return 0;
}

int audio_worklets_pending_reclaim(void) {
    return 0;
}

unsigned int audio_worklets_deferred_reclaims(void) {
    return 0;
}

unsigned int audio_worklets_param_retries(void) {
    return 0;
}

void audio_worklets_clay_create(int busIndex, int instanceId) {
    (void)busIndex; (void)instanceId;
}

void audio_worklets_clay_destroy(int busIndex, int instanceId) {
    (void)busIndex; (void)instanceId;
}

void audio_worklets_clay_process(int busIndex, int instanceId, float* aBuffer,
                                 unsigned int aSamples, unsigned int aChannels,
                                 float aSamplerate, double time) {
    (void)busIndex; (void)instanceId; (void)aBuffer; (void)aSamples; (void)aChannels;
    (void)aSamplerate; (void)time;
}

int audio_worklets_clay_bus_ready(int busIndex) {
    (void)busIndex;
    return 0;
}

}
