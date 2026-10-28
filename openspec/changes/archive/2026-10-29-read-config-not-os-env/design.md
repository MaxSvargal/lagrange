## Context

`Lagrange.Config` is the test-overridable wrapper over `Application` env;
`Lagrange.Env` the same over OS env. Both are invisible to `env_lines`.
Inventory of OS-env reads in package `lib/` (`System.*_env`,
`Lagrange.Env.get`):

- `accounts/identity_url.ex:37`, `mailer/identity.ex:44` and
  `metering/changes/deidentify_tenant_records.ex:133` are inside raise
  message text; the code reads `Lagrange.Config` (`identity_url.ex:25`,
  `deidentify_tenant_records.ex:124`).
- `engine/executor/recording/secrets.ex:55` reads values to redact them.
- `model_access/credentials/env.ex:8` is the default provider of
  `Lagrange.ModelAccess.Credentials.provider/0`, which a product replaces by
  config; it feeds the CLI child env.
- `model_access/cli/stream.ex:77` runs in the test build only.
- `platform/platform_release_database.ex:31,40` runs under release `eval`.
- `mix/tasks/lagrange.db.preflight.ex:65` is a mix task.
- `storage/repository/availability.ex:50` reads `PATH`.
- `test_kit/examples/formatter.ex:40` is the test kit.

No code that serves requests reads OS env today. The rule and the gate keep
it that way.

## Decisions

- **Config keys, mapped by the product.** The keys exist; this change keeps
  them and checks them. Alternative: rename the env vars `LAGRANGE_*`.
  Rejected: a library that names the operator's variables makes every
  product use its names; a config key lets each product keep its own.
- **The three keys are checked at boot.** `boot!/0` adds three checks to the
  list from `check-the-product-at-boot`. A missing identity key stops the
  boot instead of a customer's first mail; a missing or short (< 32 bytes)
  deidentification key stops it instead of a tenant deletion halfway. The
  readers keep their raise for a test env that skips `boot!/0`.
- **The new rates key wins.** When both `Lagrange.Billing, rates:` and
  `Lagrange.Billing.Rates, rates:` are set, the new one is read and the boot
  logs one warning naming the old key. Alternative: merge the pairs.
  Rejected: two sources for one rate are a wrong charge waiting to happen.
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

- [A product relied on the lazy raise, e.g. a worker node that never sends
  mail] → the boot check names the key; axonn and Reelsberry set all three
  today (axonn `runtime.exs:80-82,289-328`).
- [A test suite boots without the keys] → the test config of Lagrange and of
  each product sets them; `boot!/0` is the only caller of the checks.
- [`rates:` moves] → both keys are read for one pin, so neither order of
  upgrade drops a product's rates.

## Migration Plan

Lagrange ships the boot checks and the new rates key with the old key read
for one pin; axonn and Reelsberry move `rates:`; the old key goes in the
next pin. Rollback: reverting the pin bump restores lazy checks; no stored
data changes.
