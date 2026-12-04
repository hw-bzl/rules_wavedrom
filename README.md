# rules_wavedrom

Bazel rules for [WaveDrom](https://wavedrom.com), rendering timing diagrams, bit fields and logic circuits to SVG without a Node.js toolchain.

Documentation is hosted at:

**<https://hw-bzl.github.io/rules_wavedrom/>**

## Quickstart

```python
# MODULE.bazel
bazel_dep(name = "rules_wavedrom", version = "0.0.1")
```

```python
# BUILD.bazel
load("@rules_wavedrom//wavedrom:wavedrom_svg.bzl", "wavedrom_svg")

wavedrom_svg(
    name = "handshake",
    src = "handshake.json5",
)
```

See [CONTRIBUTING.md](CONTRIBUTING.md) to work on the rules.
