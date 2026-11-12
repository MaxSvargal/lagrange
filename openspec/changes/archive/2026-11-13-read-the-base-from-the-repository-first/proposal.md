## Why

On 2026-11-12 a `RESHER_BASE_REF=develop` left in a session's environment by
an earlier session made commit hooks compare against `develop` after the
product's base became `main`. The checks passed or failed against the wrong
commit range and nothing said which base was used or where it came from.

The platform side already prefers the repository: `Gatehouse.Base.ref/1`
returns `--base`, else the `base:` setting of `.gatehouse.exs`, else `main`
(`base.ex:26-27`, `Config.override/1` at `config.ex:66`, `Config.get/3` at
`config.ex:150`). It reads no environment variable and does not report the
source. The stale value came from a product-side session hook that read its
own variable (no Lagrange script reads a base variable: the plugin's
`session-start.sh` and `precommit.sh` under
`packages/gatehouse_openspec/priv/claude_plugin/scripts/` name none). Each
product hook then decides the base on its own, and a stale environment wins
over the repository.

## What Changes

- **One resolution with a named source** (`testing/FR-1214`).
  `Gatehouse.Base.resolve/1` returns the ref and its source: `--base`, the
  explicit override variable `GATEHOUSE_BASE`, `.gatehouse.exs`, or the
  default. `Base.ref/1` keeps its result.
- **Every diff gate says which it used** (`testing/FR-1215`). A diff check
  prints `base: REF (from SOURCE)` once, records it in its verdict, and warns
  when an environment override differs from the setting of `.gatehouse.exs`.
- **Hooks ask the platform** (`testing/FR-1216`). `mix gatehouse.base` prints
  the resolved ref and source; the plugin and product hook scripts call it
  instead of reading their own variable.

## Non-Goals

- Editing RESHER's hooks: they are the product's, and this change gives them
  the command to call.
- Changing the diff computation of `verification/FR-1003`.

## Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1214` to `testing/FR-1216`.

## Impact

- `packages/gatehouse`: `Gatehouse.Base`, `Gatehouse.Config`, a new
  `mix gatehouse.base`; `packages/gatehouse_openspec` plugin scripts.
- Ids `testing/FR-1214` to `testing/FR-1216` were reserved with
  `mix gatehouse.openspec.id_next`.

## Consumers

- RESHER: through `packages/gatehouse/lib/gatehouse/base.ex`, its hooks replace `RESHER_BASE_REF` with the command. Cost: one
  `mix` call per hook, or a cached value per session.
  Escape hatch: `GATEHOUSE_BASE` set on purpose.
- Axonn, Reelsberry: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12: a stale `RESHER_BASE_REF=develop` made commit hooks compare
  against the wrong base after the base became `main`.
