## Context

Each package split left a compatibility package, so that products kept
compiling. One has a date that the gate does not read. The other has no
date. Every piece of a clean removal already exists: the upgrader, the pin
bump task and the canary. The change only orders them so that removal
happens in one change.

## Decisions

- **One change removes the package.** Ship the rewrite, run the canary on
  the rewritten products, then delete. Alternative: ship the upgrader now
  and delete after the date. That keeps a second release on the
  compatibility path, and nobody owns the follow-up, so it is rejected.
- **The rewrite lives in `lagrange_kernel.upgrade`.** That upgrader
  already moves products across the kernel's renames, and it already
  drops a `config :lagrange_platform` key (`lagrange_kernel.upgrade.ex:8`). Alternative: a new
  `lagrange_platform.upgrade`. It would be deleted together with its
  package, which breaks an upgrade across that ref, so it is rejected.
- **Add only what is missing.** A product that lists a package keeps its
  line and options.
- **The tests move to the kernel.** The tenancy export lives in the
  kernel, and its tests need billing and storage only in `:test`. Both are
  already test dependencies of other packages.
- **The description is the date's home.** This keeps it in one place, and
  `lagrange_fonts` already writes it there.

## Reuse record

- `Mix.Tasks.LagrangeKernel.Upgrade` and `Lagrange.Product.Upgrade`: an
  Igniter rewrite over `mix.exs`, and the `--dry-run` path.
- `Mix.Tasks.Lagrange.Upgrade`: its per-package upgrader dispatch
  (`platform/FR-075`).
- `Gatehouse.Deprecations`: its date parse and its `fail_after:` rule.
- `mix lagrange.canary` and `ops/canary.exs`: the proof that both products
  build.
- `forbid-restating-lagrange-deps`: after the rewrite, its check sees no
  restated kernel line, because the product names the kernel directly.

## Risks / Trade-offs

- **A product not in the canary.** It finds out at its next bump.
  Mitigation: the upgrader does the edit, and a hand bump fails to resolve
  `lagrange_platform` with a clear Mix error.
- **reelsberry gains a dependency it may not use.** Mitigation: an open
  question to its owner.

## Open Questions

- Should reelsberry get `lagrange_billing`, or does it not use billing?
- Should the other packages due on 2026-12-31 go in this change, or each in
  its own?
