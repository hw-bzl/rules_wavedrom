# Rules

Two public rules, both re-exported from `//wavedrom:defs.bzl`.

| Rule | Produces | Consumes |
|---|---|---|
| `wavedrom_svg` | an SVG | a WaveDrom source |
| `wavedrom_toolchain` | `WavedromToolchainInfo` | one executable taking `--input <source> --svg <output>` |

- [`wavedrom_svg`](./wavedrom_svg.md) renders `signal` (timing diagram), `assign` (logic circuit) and `reg` (bit field) sources.
- [`wavedrom_toolchain`](./wavedrom_toolchain.md) binds the rendering executable to the toolchain type `wavedrom_svg` resolves.

Both actions support path mapping (`--experimental_output_paths=strip`).
