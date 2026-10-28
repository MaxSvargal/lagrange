## Why

`Gatehouse.PackageSurface` reads source with `Code.string_to_quoted/2` and
counts only other packages as callers. So 809 functions called inside
their own package sit in the same baseline as about 41 dead ones, and the
baseline cannot tell them apart. About 35 of the 41 were one pattern: a
zero-arity `def` returning a module attribute, added for a test, whose
test later changed. Nothing stops the next one at the commit that adds it.

Depends on: `fail-the-gate-on-stale-rows` (rows that stop holding fail),
`delete-the-unused-public-surface` (the baseline is cleaned first, so this
change starts from dead and test-only rows only),
`check-the-products-at-lagrange-head` (the canary supplies product
callers), `move-the-generic-source-rules-into-gatehouse` (the added-lines
rule is a gatehouse source rule).

Overlap: the `package_surface` speed-up (axonn `db2d27645e`, ~24 s to
~7 s) keeps its one glob per consumer root for product sources; caller
data for Lagrange's own packages moves to the compiler manifest, which
costs no extra compile.

## What Changes

- **Caller data from the compiler.** `package_surface` reads calls from
  the compile manifests `mix xref callers` reads, or a compile tracer
  where the manifest lacks call sites, not from parsed source. Each public function gets one class:
  `dead`, `test-only`, `own-package`, `cross-package`, `product` (called
  from axonn or Reelsberry, from the canary's checkout) or `callback`
  (`@impl`, or a behaviour named in `.gatehouse.exs` `callbacks:`, such as
  `AshAuthentication.Secret`).
- **What the baseline may hold.** Only `dead` and `test-only` rows. An
  `own-package` function must be `@doc false` or in a module of
  `tier: :internal`; otherwise the step fails naming it.
- **Added-lines rule** in `precommit`, on the diff only:
  - a new public `def` with no caller in `lib/` outside its module, and no
    `@impl`, `@doc false` or mention in the package's usage rules, fails
    with the hint "make it `defp`, add `@doc false`, or name it in
    usage-rules.md";
  - a new zero-arity `def` whose body is a bare module attribute and whose
    only callers are tests fails with the hint "assert the behaviour the
    attribute drives".

## Non-Goals

- Deleting code (`delete-the-unused-public-surface`; later, the
  maintenance pass).
- Dynamic callers the compiler cannot see beyond the `callbacks:` list.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-305` (public functions are classified by
  compiler caller data) and `testing/FR-306` (a new uncalled public
  function fails at the commit that adds it).

## Impact

`packages/gatehouse/lib/gatehouse/package_surface*`, a new gatehouse source
rule, `.gatehouse.exs` (`callbacks:`), every `surface.baseline`. Metric:
baseline rows (target: dead + test-only only, then 0); ratchet: the
baseline, which only shrinks.

## Consumers

- axonn and Reelsberry: the added-lines rule runs on their diffs when they
  enable the gatehouse source rules.

Cost: one reader change, one source rule. Escape hatch: `@doc false`.
