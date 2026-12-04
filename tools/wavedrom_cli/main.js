// The JavaScript half of `wavedrom_cli`: a CommonJS loader over the modules
// compiled into the binary, and the rendering `main.c` calls into.
//
// `main.c` provides three globals:
//   __modules()    the ids of every embedded module
//   __source(id)   the text of an embedded module, or undefined
//   __compile(id)  an embedded module as `function (module, exports, require)`
//   __stderr(text) writes a line to stderr

(() => {
    'use strict';

    const cache = {};

    function normalize(path) {
        const parts = [];
        for (const part of path.split('/')) {
            if (part === '..') {
                parts.pop();
            } else if (part !== '.' && part !== '') {
                parts.push(part);
            }
        }
        return parts.join('/');
    }

    function exists(id) {
        return __source(id) !== undefined;
    }

    function resolveFile(path) {
        for (const candidate of [path, path + '.js', path + '.json', path + '/index.js']) {
            if (exists(candidate)) {
                return candidate;
            }
        }
        return undefined;
    }

    // The subset of Node's algorithm the embedded packages need: relative
    // paths, `<package>/<path>`, and a bare `<package>` through the `main`
    // of its `package.json`. Packages are flat, so there is no
    // `node_modules` walk.
    function resolve(request, parent) {
        const relative =
            request === '.' ||
            request === '..' ||
            request.startsWith('./') ||
            request.startsWith('../');
        const path = normalize(
            relative ? parent.slice(0, parent.lastIndexOf('/') + 1) + request : request,
        );

        let id = resolveFile(path);
        if (id === undefined && exists(path + '/package.json')) {
            const main = JSON.parse(__source(path + '/package.json')).main || 'index.js';
            id = resolveFile(normalize(path + '/' + main));
        }
        if (id === undefined) {
            throw new Error(
                `Cannot find module '${request}' required by '${parent}'. ` +
                    'Only the modules embedded in wavedrom_cli are available.',
            );
        }
        return id;
    }

    function load(id) {
        if (cache[id] !== undefined) {
            return cache[id].exports;
        }
        const module = { exports: {} };
        cache[id] = module;
        if (id.endsWith('.json')) {
            module.exports = JSON.parse(__source(id));
        } else {
            __compile(id)(module, module.exports, (request) => load(resolve(request, id)));
        }
        return module.exports;
    }

    function require(request) {
        return load(resolve(request, 'wavedrom_cli/main.js'));
    }

    const log = (...args) => {
        __stderr(args.join(' '));
    };
    globalThis.console = { log: log, info: log, warn: log, error: log };

    globalThis.__version = () => require('wavedrom/package.json').version;

    // What the `wavedrom` package's own `bin/cli.js` does.
    globalThis.__render = (text) => {
        const json5 = require('json5');
        const stringify = require('onml/stringify.js');
        const renderAny = require('wavedrom/lib/render-any.js');

        // Every skin the embedded `wavedrom` ships, as the set differs
        // between its versions.
        const skins = Object.assign(
            {},
            ...__modules()
                .filter((id) => /^wavedrom\/skins\/[^/]+\.js$/.test(id))
                .map((id) => require(id)),
        );

        return stringify(renderAny(0, json5.parse(text), skins));
    };
})();
