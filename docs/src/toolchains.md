# Custom toolchains

rules_wavedrom registers a toolchain of its own, so most users never declare one. Declare your own to render with another version of `wavedrom`, or another renderer altogether.

The interface is one executable, invoked as:

```
<executable> --input <source> --svg <output>
```

These are the flags of the [`wavedrom-cli`](https://www.npmjs.com/package/wavedrom-cli) npm package. Bind anything that honors them to a [`wavedrom_toolchain`](./wavedrom_toolchain.md) and register it from the root module, where it takes precedence over the one rules_wavedrom registers.

## Example: the npm package through rules_js

The `wavedrom-cli` npm package as a `js_binary` from [rules_js](https://github.com/aspect-build/rules_js), which renders under Node.js with the version your lockfile resolves:

```python
# BUILD.bazel
load("@npm//:wavedrom-cli/package_json.bzl", wavedrom_cli = "bin")
load("@rules_wavedrom//wavedrom:wavedrom_toolchain.bzl", "wavedrom_toolchain")

wavedrom_cli.wavedrom_cli_binary(
    name = "wavedrom_cli",
)

wavedrom_toolchain(
    name = "wavedrom_toolchain_def",
    # A `js_binary` run by an action changes into `BAZEL_BINDIR` first. The
    # paths it is given are relative to the execution root, so it stays there.
    env = {"BAZEL_BINDIR": "."},
    wavedrom = ":wavedrom_cli",
)

toolchain(
    name = "wavedrom_toolchain",
    toolchain = ":wavedrom_toolchain_def",
    toolchain_type = "@rules_wavedrom//wavedrom:toolchain_type",
)
```

```python
# MODULE.bazel
register_toolchains("//:wavedrom_toolchain")
```
