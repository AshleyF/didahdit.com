#include "ToneSignal.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

struct ToneSignal {
    atomic_uint requestedFrequency;
    atomic_bool reset;
    double sampleRate;
    double frequency;
    double phase;
    double level;
};

static const double tau = 6.28318530717958647692;

ToneSignal *toneSignalCreate(double sampleRate) {
    if (sampleRate <= 0) return NULL;
    ToneSignal *signal = calloc(1, sizeof(*signal));
    if (signal) {
        atomic_init(&signal->requestedFrequency, 0);
        atomic_init(&signal->reset, 0);
        signal->sampleRate = sampleRate;
    }
    return signal;
}

void toneSignalDestroy(ToneSignal *signal) {
    free(signal);
}

void toneSignalSetFrequency(ToneSignal *signal, unsigned int frequency) {
    atomic_store_explicit(&signal->requestedFrequency, frequency, memory_order_relaxed);
}

void toneSignalReset(ToneSignal *signal) {
    toneSignalSetFrequency(signal, 0);
    atomic_store_explicit(&signal->reset, 1, memory_order_release);
}

void toneSignalRender(ToneSignal *signal, float *samples, size_t count) {
    if (atomic_exchange_explicit(&signal->reset, 0, memory_order_acquire)) {
        signal->level = 0;
        signal->phase = 0;
    }
    const unsigned int frequency = atomic_load_explicit(&signal->requestedFrequency, memory_order_relaxed);
    if (!frequency && signal->level == 0) {
        memset(samples, 0, count * sizeof(*samples));
        return;
    }
    if (frequency) signal->frequency = frequency;
    const double phaseStep = tau * signal->frequency / signal->sampleRate;
    const double levelStep = 1 / (signal->sampleRate * 0.009);
    for (size_t i = 0; i < count; i++) {
        const double envelope = 0.5 - 0.5 * cos(0.5 * tau * signal->level);
        samples[i] = (float)(0.30 * envelope * sin(signal->phase));
        signal->level = frequency ? fmin(1, signal->level + levelStep) : fmax(0, signal->level - levelStep);
        signal->phase += phaseStep;
        if (signal->phase >= tau) signal->phase -= tau;
    }
}
