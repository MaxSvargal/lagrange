## Decisions

The kit decides from its own location, as it does for `lockfile` and `deps_path`. A workspace checkout has `../../deps`. A product's `deps/lagrange` checkout has none, since a product pins it with `compile: false` and never fetches its deps. Outside the workspace the kit sits at `<product>/deps/lagrange/packages/lagrange_web_kit`, so `../../../../_build/lagrange_web_kit` is a directory the product owns, apart from the product's own `_build/<env>`. The product's own compiled deps carry the product's config, so the kit's project must not reuse them.

## Reuse

- Mix's `build_path` project option: adopted; `MIX_BUILD_PATH` and `MIX_BUILD_ROOT` still win over it.
- Mix's dependency config: adopted; a dependency gets the parent's build path, so the option is read only when the kit is the project.

## Alternatives

A kit task that sets `MIX_BUILD_ROOT` for the extraction was rejected: Axonn would have to change its alias, and any other way of running the kit as a project would still build inside deps.
