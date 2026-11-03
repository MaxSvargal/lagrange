## Why

Axonn's web app extracts the web kit's gettext catalogue by running `mix gettext.extract` with the kit's directory under `deps/lagrange` as the project. Run that way, the kit builds into its own `_build`, inside the product's deps. A deps directory copied from another checkout carries that `_build`, and on 2026-11-04 its links into a third worktree dangled in Axonn's release worktree until they were removed by hand.

## What Changes

- The kit's `mix.exs` picks its `build_path` the way it picks `lockfile` and `deps_path`. In the Lagrange workspace, where `../../deps` exists, it stays `_build`. Run from a product's deps, it is `_build/lagrange_web_kit` beside the product's `deps`.

## Non-Goals

- No change to the kit compiled as a dependency. Mix gives a dependency the product's build path then.
- No change to Axonn's alias. It builds outside deps once its pin takes this.

## Capabilities

### New Capabilities

### Modified Capabilities

- `platform`: adds `platform/FR-107`, the web kit run as its own project builds outside a product's deps.

## Impact

`packages/lagrange_web_kit/mix.exs`. A product that runs the kit's tasks from its deps builds them under its own `_build` after its next pin move. The old `_build` inside the kit is left alone and no longer read.
