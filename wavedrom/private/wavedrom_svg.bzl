"""The `wavedrom_svg` rule implementation."""

load(":utils.bzl", "TOOLCHAIN_TYPE")

def _wavedrom_svg_impl(ctx):
    toolchain = ctx.toolchains[TOOLCHAIN_TYPE].wavedrom_info

    out = ctx.outputs.out
    if not out:
        out = ctx.actions.declare_file(ctx.label.name + ".svg")

    args = ctx.actions.args()
    args.add("--input", ctx.file.src)
    args.add("--svg", out)

    ctx.actions.run(
        executable = toolchain.wavedrom,
        arguments = [args],
        inputs = [ctx.file.src],
        outputs = [out],
        env = toolchain.env,
        # Every path reaches the executable through `Args`, so Bazel can
        # rewrite them under `--experimental_output_paths=strip`.
        execution_requirements = {"supports-path-mapping": ""},
        mnemonic = "WavedromSvg",
        progress_message = "Rendering WaveDrom diagram %{label}",
        toolchain = TOOLCHAIN_TYPE,
    )

    return [DefaultInfo(files = depset([out]))]

wavedrom_svg = rule(
    implementation = _wavedrom_svg_impl,
    doc = """Renders a [WaveDrom](https://wavedrom.com) source to an SVG.

The source is WaveJSON as the WaveDrom editor accepts it: JSON5, so keys may
be unquoted and comments are allowed. `signal` (timing diagram), `assign`
(logic circuit) and `reg` (bit field) sources are all rendered.

```python
load("@rules_wavedrom//wavedrom:wavedrom_svg.bzl", "wavedrom_svg")

wavedrom_svg(
    name = "handshake",
    src = "handshake.json5",
)
```""",
    attrs = {
        "out": attr.output(
            doc = "The SVG to write. Defaults to `<name>.svg`.",
        ),
        "src": attr.label(
            doc = "The WaveDrom source.",
            allow_single_file = True,
            mandatory = True,
        ),
    },
    toolchains = [TOOLCHAIN_TYPE],
)
