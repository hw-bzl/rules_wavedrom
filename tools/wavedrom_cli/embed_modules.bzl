"""Embeds JavaScript sources into a C source file."""

_NODE_MODULES = "node_modules/"

def _module_id(file):
    """The path `require()` knows a file by: its path under `node_modules`."""
    _, found, module_id = file.path.partition(_NODE_MODULES)
    if not found:
        fail("{} is not under a `node_modules` directory.".format(file.path))
    return module_id

def _embed_modules_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".c")

    modules = {_module_id(file): file for file in ctx.files.packages}
    for target, module_id in ctx.attr.modules.items():
        files = target[DefaultInfo].files.to_list()
        if len(files) != 1:
            fail("{} must be a single file to be the module `{}`".format(target.label, module_id))
        modules[module_id] = files[0]

    output_args = ctx.actions.args()
    output_args.add(out)

    # The manifest: a module id and the file embedded as it, on alternating
    # lines. Files are added as `File`s for Bazel to map their paths.
    manifest_args = ctx.actions.args()
    manifest_args.use_param_file("%s", use_always = True)
    manifest_args.set_param_file_format("multiline")
    for module_id, file in sorted(modules.items()):
        manifest_args.add(module_id)
        manifest_args.add(file)

    ctx.actions.run(
        executable = ctx.executable._embed,
        arguments = [output_args, manifest_args],
        inputs = modules.values(),
        outputs = [out],
        execution_requirements = {"supports-path-mapping": ""},
        mnemonic = "WavedromEmbedModules",
        # `_embed` is an ordinary dependency, not part of a toolchain.
        toolchain = None,
        progress_message = "Embedding JavaScript modules %{label}",
    )
    return [DefaultInfo(files = depset([out]))]

embed_modules = rule(
    doc = "Generates the C source defining `wavedrom_modules` (see `modules.h`).",
    implementation = _embed_modules_impl,
    attrs = {
        "modules": attr.label_keyed_string_dict(
            doc = "Single files mapped to the module id each is embedded as.",
            allow_files = True,
        ),
        "packages": attr.label_list(
            doc = "Files under a `node_modules` directory, such as the `:files` of an `npm_packages` repository. Each is embedded as its path under `node_modules`.",
            allow_files = True,
        ),
        "_embed": attr.label(
            default = Label("//tools/wavedrom_cli:embed"),
            executable = True,
            cfg = "exec",
        ),
    },
)
