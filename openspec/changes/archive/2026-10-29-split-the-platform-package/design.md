## Context

Module counts are `^defmodule` lines in each `lib`. The service counts
inside `lagrange_platform` are:

| service | modules |
|---|---|
| Accounts | 87 |
| Billing | 39 |
| Tenancy | 36 |
| Operators | 33 |
| Assets | 18 |
| Storage | 16 |
| Product | 16 |
| Webhooks | 15 |
| Metering | 15 |
| Platform | 12 |
| Passkeys | 10 |
| Effects | 6 |
| Mailer | 5 |
| helpers | 12 |

## Decisions

- **A package per extension, not per context.**
  - Metering and webhooks stay in the kernel package because kernel code
    names them: accounts has the Telegram inbound handler, and billing
    and model access record usage.
  - Assets and storage are one package: Assets names Storage 31 times,
    and Storage names Assets twice.
- **Merging by cohesion:**
  - `lagrange_payments` has one dependent, the platform's billing.
  - `lagrange_media` has one dependent, model access.
  - `lagrange_ai` sits beside model access, which axonn uses with it.
  - `lagrange_fonts` already depends on `lagrange_site`.

  Each micro-package without an independent consumer merges into the
  package that uses it.
- **Canvas stays separate.** It has no shared dependency to merge into.
  With axonn as its only consumer it could return to axonn, but that
  contradicts the user's extraction direction, so it stays.
- **Every module keeps its name**, so no stored-name migration is needed.
- **Layout.** Each extension package holds its contract at
  `lib/lagrange/<ext>/extension.ex` (`Lagrange.Billing.Extension` in
  `lagrange_billing/lib/lagrange/billing/extension.ex`).
- **Config keys keep their app for one pin.** Products set
  `config :lagrange_platform, Lagrange.Billing.Rates, ...` and similar
  today. A moved module reads its own app's key first and
  `:lagrange_platform` second, and the boot logs one warning per key read
  from the old app. The keys move to their new app once the fallback ends
  (Open Questions).
- **Migrations move with their package and keep their versions.**
  `schema_migrations` holds versions only, so an existing database sees no
  new migration. A fresh database must run every package's migrations: the
  registered set's `migrations_path/0` replaces `migration_apps`, and a
  first-run test migrates an empty database and compares it with a schema
  dump taken before the split.

## Reuse record

- `mix lagrange.gen.extension` from `add-the-extension-contract`.
- The per-package `api.snapshot` gate, with the rows moved between files.

## Enforcement

- `gatehouse.api` grades that no module disappears. A row may move
  between snapshots, but not drop.
- Boundary grades that the kernel package does not name billing or
  storage.

## Risks / Trade-offs

- **Hidden kernel-to-billing calls.** Mitigation: the dependency matrix
  shows only `product/dsl.ex` naming `LagrangePayments`. It moves into
  billing's DSL section.
- **A large diff.** Mitigation: moves only, one package at a time, with
  the suites green between each.
- **A product pins a package that no longer exists.** `lagrange_platform`
  stays as a dependency-only package, so a product's `{:lagrange_platform,
  ...}` entry resolves the new packages with no edit.
- **Rollback.** Reverting the pin restores one package; module names,
  config keys and migration versions are unchanged, so no data changes.

## Open Questions

Resolved by the user, 2026-10-29, taking the recommended option:

- Config keys move to the new apps (`:lagrange_billing`,
  `:lagrange_storage`) once the one-pin fallback ends: a name takes the
  prefix of the code that reads it.
