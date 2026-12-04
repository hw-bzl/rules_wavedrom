import js from '@eslint/js';

export default [
    {
        ignores: ['**/bazel-*/**'],
    },
    js.configs.recommended,
    {
        // `main.js` is evaluated by QuickJS as a script, with these globals
        // provided by `main.c`.
        files: ['tools/wavedrom_cli/**/*.js'],
        languageOptions: {
            ecmaVersion: 2023,
            sourceType: 'script',
            globals: {
                __compile: 'readonly',
                __modules: 'readonly',
                __source: 'readonly',
                __stderr: 'readonly',
            },
        },
    },
];
