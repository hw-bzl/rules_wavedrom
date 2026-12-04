# rules_wavedrom

Bazel rules for [WaveDrom](https://wavedrom.com), rendering timing diagrams, bit fields and logic circuits from WaveJSON to SVG.

The public surface is two rules:

- **`wavedrom_svg`** renders a WaveDrom source to an SVG.
- **`wavedrom_toolchain`** binds the executable that does the rendering. One is registered for you, so most users never declare it.

Diagrams are rendered by the upstream `wavedrom` JavaScript, built into a small renderer that needs only a C toolchain. There is no Node.js, `rules_nodejs` or `aspect_rules_js` in the dependency graph. Only SVG output is supported.

## Setup

### MODULE.bazel

```python
bazel_dep(name = "rules_wavedrom", version = "0.0.1")
```

Nothing needs registering. rules_wavedrom registers a toolchain with no platform constraints that builds its renderer from source. It works the same from a release or from any commit (`git_override`, `local_path_override`). To render with something else, see [Custom toolchains](./toolchains.md).

### Render a diagram

```python
# BUILD.bazel
load("@rules_wavedrom//wavedrom:wavedrom_svg.bzl", "wavedrom_svg")

wavedrom_svg(
    name = "handshake",
    src = "handshake.json5",
)
```

```js
// handshake.json5
{
    signal: [
        { name: 'clk', wave: 'p......' },
        { name: 'valid', wave: '0.1..0.' },
        { name: 'ready', wave: '0...10.' },
        { name: 'data', wave: 'x.=..x.', data: ['D0'] },
    ],
}
```

`bazel build //:handshake` writes `handshake.svg`.

A complete, buildable version of this lives in [`examples/simple`](https://github.com/hw-bzl/rules_wavedrom/tree/main/examples/simple).
