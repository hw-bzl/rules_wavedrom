"""The packages of a `package-lock.json`, fetched without any JavaScript tooling.

A module extension reads the lockfile and declares a repository per package,
so Bazel fetches them in parallel and caches each on its own. A hub repository
named by the tag collects them as `:files`.
"""

load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")

_NODE_MODULES = "node_modules/"

# Files of a package worth embedding.
_SRCS = [
    "node_modules/**/*.js",
    "node_modules/**/*.json",
]

# Prebuilt browser bundles and tooling, which `require()` never reaches.
_EXCLUDE = [
    "node_modules/**/bin/**",
    "node_modules/**/build/**",
    "node_modules/**/dist/**",
    "node_modules/**/eslint.config.js",
    "node_modules/**/test/**",
    "node_modules/**/*.min.js",
    "node_modules/wavedrom/wavedrom*.js",
]

_PACKAGE_BUILD_FILE = """\
filegroup(
    name = "files",
    srcs = glob(
        {srcs},
        allow_empty = True,
        exclude = {exclude},
    ),
    visibility = ["//visibility:public"],
)
""".format(
    srcs = repr(_SRCS),
    exclude = repr(_EXCLUDE),
)

_HUB_BUILD_FILE = """\
filegroup(
    name = "files",
    srcs = {srcs},
    visibility = ["//visibility:public"],
)
"""

def _npm_hub_impl(repository_ctx):
    repository_ctx.file("BUILD.bazel", _HUB_BUILD_FILE.format(
        srcs = json.encode_indent(
            ["@{}//:files".format(repo) for repo in repository_ctx.attr.packages],
            indent = "    ",
        ),
    ))

_npm_hub = repository_rule(
    doc = "Collects the package repositories of one lockfile as `:files`.",
    implementation = _npm_hub_impl,
    attrs = {
        "packages": attr.string_list(
            doc = "The names of the package repositories.",
            mandatory = True,
        ),
    },
)

def _package_repository_name(hub, package):
    """The repository of one package: `<hub>__<package>`, without `@` and `/`."""
    return "{}__{}".format(hub, package.replace("@", "").replace("/", "_"))

def _npm_impl(module_ctx):
    for module in module_ctx.modules:
        for tag in module.tags.package_lock:
            lock = json.decode(module_ctx.read(tag.package_lock))
            if "packages" not in lock:
                fail("{} has no `packages`. Only `lockfileVersion` 2 and 3 are supported.".format(tag.package_lock))

            repos = []
            for path, package in lock["packages"].items():
                # The root project, and anything only `devDependencies` pull in.
                if not path or package.get("dev"):
                    continue
                if package.get("link"):
                    fail("{}: `{}` is a link, which is not supported.".format(tag.package_lock, path))
                if not path.startswith(_NODE_MODULES) or _NODE_MODULES in path[len(_NODE_MODULES):]:
                    fail((
                        "{}: `{}` is nested under another package, which means two versions of it " +
                        "are installed. `wavedrom_cli` loads a single version of each package."
                    ).format(tag.package_lock, path))
                if not package.get("resolved") or not package.get("integrity"):
                    fail("{}: `{}` has no `resolved` URL and `integrity`.".format(tag.package_lock, path))

                name = path[len(_NODE_MODULES):]
                repo = _package_repository_name(tag.name, name)
                http_archive(
                    name = repo,
                    # Keeping the `node_modules/<package>` layout is what lets
                    # a file's path say which module it is.
                    add_prefix = path,
                    build_file_content = _PACKAGE_BUILD_FILE,
                    integrity = package["integrity"],
                    strip_prefix = "package",
                    type = "tar.gz",
                    urls = [package["resolved"]],
                )
                repos.append(repo)

            _npm_hub(
                name = tag.name,
                packages = sorted(repos),
            )

    return module_ctx.extension_metadata(reproducible = True)

npm = module_extension(
    doc = """\
Declares a repository per package of a `package-lock.json`.

Each package is downloaded from the URL the lockfile records, checked against
its integrity, and extracted. Nothing is resolved, installed or run. Packages
only `devDependencies` pull in are skipped.
""",
    implementation = _npm_impl,
    tag_classes = {
        "package_lock": tag_class(
            doc = "The packages of one lockfile, collected as `@<name>//:files`.",
            attrs = {
                "name": attr.string(
                    doc = "The name of the hub repository.",
                    mandatory = True,
                ),
                "package_lock": attr.label(
                    doc = "The `package-lock.json` to fetch the packages of.",
                    mandatory = True,
                ),
            },
        ),
    },
)
