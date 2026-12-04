"""Providers exposed by rules_wavedrom."""

WavedromToolchainInfo = provider(
    doc = "A WaveDrom toolchain: the executable that renders a source to SVG.",
    fields = {
        "env": "dict[str, str]; extra environment variables for actions.",
        "wavedrom": "FilesToRunProvider; an executable taking the flags of the `wavedrom-cli` npm package, `--input <source> --svg <output>`. Pass it as `executable` of `ctx.actions.run` so its runfiles are staged with it.",
    },
)
