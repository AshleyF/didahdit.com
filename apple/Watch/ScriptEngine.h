#include <stddef.h>

// Return a malloc-allocated JSON string, or NULL for undefined.
typedef char *(*WatchBridge)(void *, const char *);
typedef struct WatchScript WatchScript;
WatchScript *watchScriptCreate(void *owner, WatchBridge bridge);
void watchScriptDestroy(WatchScript *script);
// Returns a malloc-allocated error message, or NULL on success.
char *watchScriptEvaluate(WatchScript *script, const char *source, const char *name);

#include "ToneSignal.h"
