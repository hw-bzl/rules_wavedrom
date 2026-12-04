/**
 * @file
 * @brief wavedrom_cli: renders WaveDrom sources to SVG.
 *
 * The upstream `wavedrom` JavaScript is compiled into the binary and run by
 * QuickJS, so nothing but this executable is needed at runtime. Flags follow
 * the `wavedrom-cli` npm package.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "quickjs.h"
#include "tools/wavedrom_cli/modules.h"

/** @brief The id of the module holding the loader and renderer. */
#define MAIN_MODULE "wavedrom_cli/main.js"

/** @brief The text printed by `--help` and after a usage error. */
static const char USAGE[] =
    "Usage: wavedrom_cli --input <path> [--svg <path>]\n"
    "\n"
    "Options:\n"
    "  -i, --input    path to the WaveDrom source, or `-` for stdin\n"
    "  -s, --svg      path to the generated SVG (default: stdout)\n"
    "  -v, --version  print the wavedrom version\n"
    "  -h, --help     print this message\n";

/**
 * @brief Looks up an embedded module.
 *
 * @param id The module id, `<package>/<path in package>`.
 * @return The module, or `NULL` when none has that id.
 */
static const struct wavedrom_module *find_module(const char *id) {
    for (size_t i = 0; i < wavedrom_modules_len; i++) {
        if (strcmp(wavedrom_modules[i].id, id) == 0) {
            return &wavedrom_modules[i];
        }
    }
    return NULL;
}

/**
 * @brief `__modules()`: the ids of every embedded module.
 *
 * @param ctx The JavaScript context.
 * @param this_val Unused.
 * @param argc Unused.
 * @param argv Unused.
 * @return An array of module ids.
 */
static JSValue js_modules(JSContext *ctx, JSValueConst this_val, int argc,
                          JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    (void)argv;
    JSValue ids = JS_NewArray(ctx);
    for (size_t i = 0; i < wavedrom_modules_len; i++) {
        JS_SetPropertyUint32(ctx, ids, (uint32_t)i,
                             JS_NewString(ctx, wavedrom_modules[i].id));
    }
    return ids;
}

/**
 * @brief `__source(id)`: the text of an embedded module.
 *
 * @param ctx The JavaScript context.
 * @param this_val Unused.
 * @param argc Unused.
 * @param argv The arguments; `argv[0]` is the module id.
 * @return The source as a string, or `undefined` when no module has that id.
 */
static JSValue js_source(JSContext *ctx, JSValueConst this_val, int argc,
                         JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    const char *id = JS_ToCString(ctx, argv[0]);
    if (id == NULL) {
        return JS_EXCEPTION;
    }
    const struct wavedrom_module *module = find_module(id);
    JS_FreeCString(ctx, id);
    if (module == NULL) {
        return JS_UNDEFINED;
    }
    return JS_NewStringLen(ctx, module->source, module->len);
}

/**
 * @brief `__compile(id)`: an embedded module as
 * `function (module, exports, require)`.
 *
 * Evaluating under the module id is what puts real paths in stack traces.
 *
 * @param ctx The JavaScript context.
 * @param this_val Unused.
 * @param argc Unused.
 * @param argv The arguments; `argv[0]` is the module id.
 * @return The function, or an exception when the module is missing or does not
 * parse.
 */
static JSValue js_compile(JSContext *ctx, JSValueConst this_val, int argc,
                          JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    const char *id = JS_ToCString(ctx, argv[0]);
    if (id == NULL) {
        return JS_EXCEPTION;
    }
    const struct wavedrom_module *module = find_module(id);
    if (module == NULL) {
        JSValue error =
            JS_ThrowReferenceError(ctx, "no embedded module '%s'", id);
        JS_FreeCString(ctx, id);
        return error;
    }

    // The prefix stays on the first line to keep line numbers intact.
    static const char prefix[] = "(function (module, exports, require) {";
    static const char suffix[] = "\n})";
    size_t len = sizeof(prefix) - 1 + module->len + sizeof(suffix) - 1;
    char *wrapped = malloc(len + 1);
    if (wrapped == NULL) {
        JS_FreeCString(ctx, id);
        return JS_ThrowOutOfMemory(ctx);
    }
    memcpy(wrapped, prefix, sizeof(prefix) - 1);
    memcpy(wrapped + sizeof(prefix) - 1, module->source, module->len);
    memcpy(wrapped + sizeof(prefix) - 1 + module->len, suffix, sizeof(suffix));

    JSValue function = JS_Eval(ctx, wrapped, len, id, JS_EVAL_TYPE_GLOBAL);
    free(wrapped);
    JS_FreeCString(ctx, id);
    return function;
}

/**
 * @brief `__stderr(text)`: writes a line to stderr.
 *
 * @param ctx The JavaScript context.
 * @param this_val Unused.
 * @param argc Unused.
 * @param argv The arguments; `argv[0]` is the text.
 * @return `undefined`.
 */
static JSValue js_stderr(JSContext *ctx, JSValueConst this_val, int argc,
                         JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    const char *text = JS_ToCString(ctx, argv[0]);
    if (text == NULL) {
        return JS_EXCEPTION;
    }
    fprintf(stderr, "%s\n", text);
    JS_FreeCString(ctx, text);
    return JS_UNDEFINED;
}

/**
 * @brief Prints the pending exception and its stack trace to stderr.
 *
 * @param ctx The JavaScript context holding the exception.
 */
static void print_exception(JSContext *ctx) {
    JSValue exception = JS_GetException(ctx);
    const char *message = JS_ToCString(ctx, exception);
    fprintf(stderr, "wavedrom_cli: %s\n",
            message != NULL ? message : "unknown error");
    JS_FreeCString(ctx, message);

    JSValue stack = JS_GetPropertyStr(ctx, exception, "stack");
    if (JS_IsString(stack)) {
        const char *trace = JS_ToCString(ctx, stack);
        if (trace != NULL) {
            fprintf(stderr, "%s", trace);
        }
        JS_FreeCString(ctx, trace);
    }
    JS_FreeValue(ctx, stack);
    JS_FreeValue(ctx, exception);
}

/**
 * @brief Reads a whole file into memory.
 *
 * @param path The file to read, or `-` for stdin.
 * @param[out] len The number of bytes read.
 * @return The contents, which the caller frees, or `NULL` on failure.
 */
static char *read_all(const char *path, size_t *len) {
    FILE *file = strcmp(path, "-") == 0 ? stdin : fopen(path, "rb");
    if (file == NULL) {
        return NULL;
    }
    size_t capacity = 1 << 16;
    size_t size = 0;
    char *buffer = malloc(capacity);
    while (buffer != NULL) {
        size += fread(buffer + size, 1, capacity - size, file);
        if (size < capacity) {
            break;
        }
        capacity *= 2;
        buffer = realloc(buffer, capacity);
    }
    if (file != stdin) {
        fclose(file);
    }
    *len = size;
    return buffer;
}

/**
 * @brief Calls a global JavaScript function that returns a string.
 *
 * @param ctx The JavaScript context.
 * @param name The name of the global function.
 * @param arg The single string argument, or `NULL` to pass none.
 * @param arg_len The length of `arg` in bytes.
 * @param[out] len The length of the result in bytes.
 * @return The result, which the caller frees with `JS_FreeCString`, or `NULL`
 *     with an exception pending.
 */
static const char *call_global(JSContext *ctx, const char *name,
                               const char *arg, size_t arg_len, size_t *len) {
    JSValue global = JS_GetGlobalObject(ctx);
    JSValue function = JS_GetPropertyStr(ctx, global, name);
    JSValue args[1];
    int argc = 0;
    if (arg != NULL) {
        args[argc++] = JS_NewStringLen(ctx, arg, arg_len);
    }
    JSValue result = JS_Call(ctx, function, global, argc, args);
    if (argc > 0) {
        JS_FreeValue(ctx, args[0]);
    }
    JS_FreeValue(ctx, function);
    JS_FreeValue(ctx, global);

    const char *text = NULL;
    if (!JS_IsException(result)) {
        text = JS_ToCStringLen(ctx, len, result);
    }
    JS_FreeValue(ctx, result);
    return text;
}

/**
 * @brief Loads the embedded JavaScript and renders the input.
 *
 * @param ctx The JavaScript context.
 * @param input The WaveDrom source to read, or `-` for stdin. Unused when
 *     `version` is set.
 * @param svg The SVG to write, or `NULL` for stdout.
 * @param version Print the wavedrom version instead of rendering.
 * @return The process exit status.
 */
static int run(JSContext *ctx, const char *input, const char *svg,
               int version) {
    JSValue global = JS_GetGlobalObject(ctx);
    JS_SetPropertyStr(ctx, global, "__source",
                      JS_NewCFunction(ctx, js_source, "__source", 1));
    JS_SetPropertyStr(ctx, global, "__compile",
                      JS_NewCFunction(ctx, js_compile, "__compile", 1));
    JS_SetPropertyStr(ctx, global, "__modules",
                      JS_NewCFunction(ctx, js_modules, "__modules", 0));
    JS_SetPropertyStr(ctx, global, "__stderr",
                      JS_NewCFunction(ctx, js_stderr, "__stderr", 1));
    JS_FreeValue(ctx, global);

    const struct wavedrom_module *main_module = find_module(MAIN_MODULE);
    if (main_module == NULL) {
        fprintf(stderr, "wavedrom_cli: %s is not embedded\n", MAIN_MODULE);
        return 1;
    }
    JSValue loaded = JS_Eval(ctx, main_module->source, main_module->len,
                             MAIN_MODULE, JS_EVAL_TYPE_GLOBAL);
    if (JS_IsException(loaded)) {
        print_exception(ctx);
        return 1;
    }
    JS_FreeValue(ctx, loaded);

    size_t len = 0;
    if (version) {
        const char *text = call_global(ctx, "__version", NULL, 0, &len);
        if (text == NULL) {
            print_exception(ctx);
            return 1;
        }
        printf("%s\n", text);
        JS_FreeCString(ctx, text);
        return 0;
    }

    size_t source_len = 0;
    char *source = read_all(input, &source_len);
    if (source == NULL) {
        fprintf(stderr, "wavedrom_cli: cannot read %s\n", input);
        return 1;
    }
    const char *text = call_global(ctx, "__render", source, source_len, &len);
    free(source);
    if (text == NULL) {
        fprintf(stderr, "wavedrom_cli: failed to render %s\n", input);
        print_exception(ctx);
        return 1;
    }

    int status = 0;
    FILE *out = svg != NULL ? fopen(svg, "wb") : stdout;
    if (out == NULL || fwrite(text, 1, len, out) != len ||
        (svg == NULL && fputc('\n', out) == EOF)) {
        status = 1;
    }
    if (out != NULL && out != stdout && fclose(out) != 0) {
        status = 1;
    }
    if (status != 0) {
        fprintf(stderr, "wavedrom_cli: cannot write %s\n",
                svg != NULL ? svg : "stdout");
    }
    JS_FreeCString(ctx, text);
    return status;
}

/**
 * @brief Parses the command line and renders.
 *
 * @param argc The number of arguments.
 * @param argv The arguments.
 * @return The process exit status.
 */
int main(int argc, char **argv) {
    const char *input = NULL;
    const char *svg = NULL;
    int version = 0;

    for (int i = 1; i < argc; i++) {
        const char *arg = argv[i];
        int has_value = i + 1 < argc;
        if ((strcmp(arg, "-i") == 0 || strcmp(arg, "--input") == 0) &&
            has_value) {
            input = argv[++i];
        } else if ((strcmp(arg, "-s") == 0 || strcmp(arg, "--svg") == 0) &&
                   has_value) {
            svg = argv[++i];
        } else if (strcmp(arg, "-p") == 0 || strcmp(arg, "--png") == 0) {
            fprintf(stderr,
                    "wavedrom_cli: PNG output is not supported, only --svg.\n");
            return 1;
        } else if (strcmp(arg, "-v") == 0 || strcmp(arg, "--version") == 0) {
            version = 1;
        } else if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0) {
            fputs(USAGE, stdout);
            return 0;
        } else {
            fprintf(stderr, "wavedrom_cli: unexpected argument: %s\n\n%s", arg,
                    USAGE);
            return 1;
        }
    }
    if (input == NULL && !version) {
        fprintf(stderr, "wavedrom_cli: --input <path> is required\n\n%s",
                USAGE);
        return 1;
    }

    JSRuntime *runtime = JS_NewRuntime();
    JSContext *ctx = runtime != NULL ? JS_NewContext(runtime) : NULL;
    if (ctx == NULL) {
        fprintf(stderr, "wavedrom_cli: cannot start the JavaScript engine\n");
        return 1;
    }
    int status = run(ctx, input, svg, version);
    JS_FreeContext(ctx);
    JS_FreeRuntime(runtime);
    return status;
}
