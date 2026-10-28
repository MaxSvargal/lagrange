## Context

`Lagrange.Config` is the test-overridable wrapper over `Application` env;
`Lagrange.Env` the same over OS env. Both are invisible to `env_lines`.
Inventory of OS-env reads in package `lib/` (`System.*_env`,
`Lagrange.Env.get`): the three in the proposal are the only ones in code that
serves requests; the rest are tooling, test kit or tenant-app code.

## Decisions

- **Config keys, mapped by the product.** Alternative: rename the env vars
  `LAGRANGE_*`. Rejected: a library that names the operator's variables makes
  every product use its names; a config key lets each product keep its own.
- **The metering key is read at boot.** `boot!/0` adds a check (the list from
  `check-the-product-at-boot`) so a missing key stops the boot instead of
  failing a tenant deletion halfway.
- **Exempt by path, not by annotation.** Paths are stable and reviewable in
  one list; per-call annotations would be comments the gate trusts.
- **Composes with O-6A.** Counting wrapper reads is O-6A; reporting OS reads
  is this rule's measurement. Both are the same step's env rows, so one
  change, one baseline rewrite.

## Reuse record

- `Gatehouse.PackageSurface.env_reads/1`: extended, not replaced.
- `Lagrange.Config.get_env/3`: reused as the reader for the new keys.
- `Lagrange.Platform.Config`: home for the identity and metering keys,
  beside `product_name:`.
- `check-the-product-at-boot` boot checks: reused for the secret.

## Enforcement

`package_surface` reports (testing/FR-291). The rule itself is report-only,
like the step; a reviewer reads the report in `mix precommit` output.

## Risks / Trade-offs

- [A product sets the env var but not the key] → the boot check names the
  key; axonn's `runtime.exs` maps them in the same pin bump.
- [`rates:` moves] → both keys are read for one pin, so neither order of
  upgrade drops a product's rates.

## Migration Plan

Lagrange ships keys with an env fallback for one pin; axonn and Reelsberry
map them; the fallback goes in the next pin.
