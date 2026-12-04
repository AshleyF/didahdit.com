#include "ScriptEngine.h"
#include "QuickJS/quickjs.h"
#include <stdlib.h>
#include <string.h>

struct WatchScript {
    JSRuntime *runtime;
    JSContext *context;
    void *owner;
    WatchBridge bridge;
};

static JSValue callHost(JSContext *context, JSValueConst self, int count, JSValueConst *args) {
    WatchScript *script = JS_GetContextOpaque(context);
    if (count != 1) return JS_ThrowTypeError(context, "Expected one bridge request");
    const char *request = JS_ToCString(context, args[0]);
    if (!request) return JS_EXCEPTION;
    char *response = script->bridge(script->owner, request);
    JS_FreeCString(context, request);
    if (!response) return JS_UNDEFINED;
    JSValue value = JS_ParseJSON(context, response, strlen(response), "<watch>");
    free(response);
    return value;
}

WatchScript *watchScriptCreate(void *owner, WatchBridge bridge) {
    WatchScript *script = calloc(1, sizeof(*script));
    if (!script) return NULL;
    script->owner = owner;
    script->bridge = bridge;
    script->runtime = JS_NewRuntime();
    if (!script->runtime) {
        free(script);
        return NULL;
    }
    JS_SetMemoryLimit(script->runtime, 24 * 1024 * 1024);
    JS_SetMaxStackSize(script->runtime, 384 * 1024);
    script->context = JS_NewContext(script->runtime);
    if (!script->context) {
        watchScriptDestroy(script);
        return NULL;
    }
    JS_SetContextOpaque(script->context, script);
    JSValue global = JS_GetGlobalObject(script->context);
    JS_SetPropertyStr(script->context, global, "watchHost",
                      JS_NewCFunction(script->context, callHost, "watchHost", 1));
    JS_FreeValue(script->context, global);
    return script;
}

void watchScriptDestroy(WatchScript *script) {
    if (!script) return;
    if (script->context) JS_FreeContext(script->context);
    JS_FreeRuntime(script->runtime);
    free(script);
}

char *watchScriptEvaluate(WatchScript *script, const char *source, const char *name) {
    JSContext *context = script->context;
    JS_UpdateStackTop(script->runtime);
    JSValue value = JS_Eval(context, source, strlen(source), name, JS_EVAL_TYPE_GLOBAL);
    char *message = NULL;
    if (JS_IsException(value)) {
        JSValue error = JS_GetException(context);
        const char *text = JS_ToCString(context, error);
        message = strdup(text ? text : "JavaScript error");
        if (text) JS_FreeCString(context, text);
        JS_FreeValue(context, error);
    }
    JS_FreeValue(context, value);
    return message;
}
