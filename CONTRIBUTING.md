# Contributing

The only tools needed are Bazel and Docker.

## Build and test

```
bazel test //...
```

The example is its own module:

```
cd examples/simple && bazel test //...
```

## Presubmit checks

Formatting and linting (Buildifier, clang-format, Prettier, ESLint) run in the image built from `tools/presubmit/Dockerfile`. CI runs the same script.

```
tools/presubmit/run.sh        # check
tools/presubmit/run.sh --fix  # apply the formatters
```

## Updating wavedrom

The JavaScript `wavedrom_cli` embeds is the `dependencies` of `package.json`. Bazel downloads exactly what `package-lock.json` records, so a version change is a lockfile change.

1. Set the `wavedrom` version in `package.json`.
2. Regenerate the lockfile with the `npm` in the presubmit image:

   ```
   tools/presubmit/npm.sh install --package-lock-only
   ```

3. Regenerate the golden files, and look at the diff to see what the new version changed:

   ```
   bazel build //tests/render:all
   cp bazel-bin/tests/render/{assign,reg}.svg tests/render/golden/
   ```

4. Run `bazel test //...` and `tools/presubmit/run.sh`.

To pick up newer versions of wavedrom's own dependencies without changing wavedrom, run `tools/presubmit/npm.sh update` in place of step 2.

If the lockfile ends up with two versions of one package (a `node_modules` path nested under another), the build fails and says so. `wavedrom_cli` loads a single version of each package.

## Updating the lint tools

Prettier and ESLint are the `devDependencies` of the same `package.json`. Change their versions there and run step 2 above. Bazel never fetches them.

Buildifier, clang-format and Node.js are pinned in `tools/presubmit/Dockerfile`. A Buildifier bump needs the checksums of the new release for both architectures.

## Updating QuickJS

The engine is the `quickjs-ng` module in `MODULE.bazel`. Bump its version and run the tests.

## Releasing

Bump `VERSION` in `version.bzl` and the `version` in `MODULE.bazel` together. Merging that to `main` runs `.github/workflows/release.yaml`.
