#ifndef DIDAHDIT_TONE_SIGNAL_H
#define DIDAHDIT_TONE_SIGNAL_H

#include <stddef.h>

typedef struct ToneSignal ToneSignal;
ToneSignal *toneSignalCreate(double sampleRate);
void toneSignalDestroy(ToneSignal *signal);
// Called on the UI thread. Zero releases the key.
void toneSignalSetFrequency(ToneSignal *signal, unsigned int frequency);
void toneSignalReset(ToneSignal *signal);
// Called only by the audio render thread.
void toneSignalRender(ToneSignal *signal, float *samples, size_t count);

#endif
