"""The `wavedrom_toolchain` rule implementation."""

load(":providers.bzl", "WavedromToolchainInfo")

def _wavedrom_toolchain_impl(ctx):
    toolchain_info = WavedromToolchainInfo(
        env = ctx.attr.env,
        wavedrom = ctx.attr.wavedrom[DefaultInfo].files_to_run,
    )
    return [
        platform_common.ToolchainInfo(
            wavedrom_info = toolchain_info,
            label = ctx.label,
        ),
    ]

wavedrom_toolchain = rule(
    implementation = _wavedrom_toolchain_impl,
    doc = """Declares a WaveDrom toolchain by binding the executable that renders diagrams.

The executable is invoked as `<wavedrom> --input <source> --svg <output>`,
the flags of the [`wavedrom-cli`](https://www.npmjs.com/package/wavedrom-cli)
npm package. Anything Bazel can `exec` that honors them works: a `js_binary`
of that package, a prebuilt renderer, a wrapper script.

rules_wavedrom registers a toolchain for a renderer it builds from source, so
declaring one is only needed to render with something else.

```python
load("@rules_wavedrom//wavedrom:wavedrom_toolchain.bzl", "wavedrom_toolchain")

wavedrom_toolchain(
    name = "wavedrom_toolchain_def",
    wavedrom = ":my_wavedrom",
)

toolchain(
    name = "wavedrom_toolchain",
    toolchain = ":wavedrom_toolchain_def",
    toolchain_type = "@rules_wavedrom//wavedrom:toolchain_type",
)
```""",
    attrs = {
        "env": attr.string_dict(
            doc = "Extra env vars applied to every action that resolves this toolchain.",
            default = {},
        ),
        # `allow_files` admits a plain file, such as a prebuilt binary. It is
        # not `allow_single_file`, which would reject wrappers such as
        # `sh_binary`, whose runfiles `files_to_run` exists to carry.
        "wavedrom": attr.label(
            doc = "Executable invoked as `<wavedrom> --input <source> --svg <output>`.",
            allow_files = True,
            executable = True,
            cfg = "exec",
            mandatory = True,
        ),
    },
)
