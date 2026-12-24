## 1. Operator decisions

- [x] 1.1 Decide the salt migration of D4: dual read with a neutral salt and a rotation, or keep the salt as a recorded `persisted:` row. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: dual read. New secrets derive with a neutral salt, each credential records the salt it was derived with, and a rotation moves the old ones over; the `old_names.tsv` row keeps its `persisted:` reason until the rotation ends. No tenant app restarts with a changed secret.
- [x] 1.2 Decide the home of `lagrange.upgrade`, `upgrade_impact`, `restated_deps`, kernel `Lagrange.Product.Upgrade` and the installers in payments and ai, given that Reelsberry names `lagrange_gen` (line 38 of Reelsberry's apps/reelsberry mix file). Options: a `lagrange_upgrade` tooling package, or the kernel. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: a `lagrange_upgrade` tooling package in the `library` layer, beside gatehouse, holding `lagrange.upgrade`, `upgrade_impact`, `restated_deps`, `Lagrange.Product.Upgrade` and the per-package upgrade steps. The kernel keeps none of it. Reelsberry's `lagrange_gen` edge is cut when 4.4 moves the generator.
- [x] 1.3 Decide whether hosting splits now (routing, placements and credentials stay; materialized app, preview, Stripe Connect and payment webhooks move to payments or Axonn) or at the 2027-02-05 decision point. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: now, together with 4.4. Hosting keeps routing, placements and credentials. Stripe Connect and the payment webhooks move to payments, with one Stripe client there; the materialized app and preview move to Axonn. The 2027-02-05 decision point is brought forward.
- [x] 1.4 Decide where the admin kit's product parts go: `packages/lagrange_admin_kit/lib/lagrange_admin_web/customer_origins.ex:20-22`, the gallery and the poster concepts. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: to Axonn, like the web kit: `customer_origins.ex` and the gallery and poster concepts. The admin kit keeps tenants, users, operators and the atlas.
- [x] 1.5 Confirm that the kernel's studio naming (passkey relying party `:studio`, studio accounts, the mail route at `packages/lagrange_kernel/lib/lagrange/accounts/notification/mail.ex:58`) becomes product configuration, and that `LagrangeWeb.Interaction` moves to Axonn. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: confirmed. The passkey relying party, the studio account and the notification route become product configuration read in the kernel's Config module, and `LagrangeWeb.Interaction` moves to Axonn.
- [x] 1.6 Decide the home of `Lagrange.Platform.Ports.*`, now in `lagrange_model_access/lib/lagrange/model_access/platform_ports/`. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: settled by `remove-confusing-names` task 3.1: the modules move under `Lagrange.ModelAccess`, the package that registers them. They are the engine's ports implemented over kernel, billing and storage, and the kernel depends on neither the engine nor model access, so they cannot live there.
- [x] 1.7 Confirm removal of `lagrange_platform` and `lagrange_test_kit_web`, both with no `lib` lines. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: confirmed. `lagrange_platform` goes in `expire-compat-packages-in-one-change` task 3.3. `lagrange_test_kit_web` has no `lib` left and goes with its `ops/layers.exs` row; `remove-confusing-names` task 3.3, written when it had `lib` modules, becomes a removal.
- [x] 1.8 Decide whether `Lagrange.Extension` gets `version/0` and a supervisor per extension (D3), and the callback ceiling per extension point. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: yes. Every extension point declares `version/0`, `Lagrange.Extension.children/1` starts under a supervisor named for its extension, and each point's callback ceiling is today's count, which only falls.
- [x] 1.9 Name the second product user of the tenant-database drainer and of the response cache (D5). Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: both go in the core by rule 1, not because they are generic. The drainer holds the connections and credentials of every tenant database, so outside the core a product would gain ambient authority over all of them (rule 4). The cache sits in the request seam and decides which tenant receives which response, and its key and purge come from the seam. The first user is Axonn's managed tier. A mechanism that rule 1 does not place in the core incubates in its product (ADR 0012, ADR 0013).
- [x] 1.10 Decide the layer moves of D7 item 1: hosting's remaining parts to `platform`, a `tooling` layer for gatehouse, gatehouse_openspec, loop, the deploy package, test_kit and `lagrange_upgrade`, and the removal of `tenant_runtime` and `platform_client`. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: accepted as D7 item 1 proposes.
- [x] 1.11 Decide the glossary of D7 items 2 and 5: the four extension words, the retired `seam`, `plugin` and `port`-as-interface, and the terms listed. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: accepted as D7 items 2 and 5 propose.
- [x] 1.12 Decide `Lagrange.Deliverables` and `Lagrange.Tracing` moving under `Lagrange.Engine` (D7 item 3), with an upgrader row. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: accepted, with an upgrader row.
- [x] 1.13 Decide the rename timing of D7 item 6: what lands now and what waits for the repository split. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: accepted as D7 item 6 proposes: layer moves, the glossary and the gate land now; module renames ride the upgrader of `remove-confusing-names`, then the window of the repository split.

## 2. Checks of this audit

- [ ] 2.1 Record the counts of D1 as `MEASURED` rows in `docs/agents/measurements.md`: `lib` lines per package, `studio` occurrences per package, extension-tier behaviours and callbacks, versioned behaviours, `reaches` exceptions. Verify each row reproduces with the `git grep` command it names. {no-behavior: a measurement} {tier: standard}
  - Recorded 2026-11-24 at 5c71a6149: the `reaches` exceptions are 10, not 9 (`platform_release_template.ex`, fc034b173), and the extension-tier callbacks 381 in 61 files, not 355 in 54, where D1 counted behaviours; the rest differ only by the day's growth.
- [ ] 2.2 Add the eleven rules of D2 to `docs/agents/conventions.md`, each with its check or `(unenforced)`, and correct CLAUDE.md:28 to cite `old_names`. Verify `mix openspec.check` passes its doc-reference step. {no-behavior: docs} {tier: standard}
  - Written 2026-11-24. The rules are a table, which `unenforced-rules.ceiling` does not count; its (unenforced) rows are nine. CLAUDE.md keeps `package_surface` beside `old_names.tsv`: it holds the second half of that line, the `Application` env read.

## 3. Gate follow-ups

Each is its own change, drafted from this design.

- [ ] 3.1 Draft `name-no-product-in-any-package` for D3 `product_names`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.2 Draft `cap-each-package-budget` for D3 `package_budget`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.3 Draft `check-every-extension-point` for D3 `extension_points`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.4 Draft `cap-the-reaches-exceptions` and `write-each-fact-once` for the `reaches` ceiling and `duplicates`. Verify the drafts pass `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}

## 4. Split follow-ups

Each is its own change, drafted after the decision it names.

- [ ] 4.1 Supervise each extension apart (after 1.8): one supervisor per extension under `Lagrange.Platform`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.2 Version every extension point and ship its kit (after 1.8): `Lagrange.Extension`, `LagrangePayments.Provider`, the kernel behaviours, the hosting behaviours and the engine's unversioned ones; kits leave the `Mix.env() == :test` wrapper, with `ship-conformance-kits-with-dsl-packages`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.3 Scope engine handles to one tenant: `Engine.Store`, `Engine.Tenants`, the Hosting port's global reads. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 4.4 Move the generator and the tenant app runtime to Axonn, keeping the upgrade tooling where 1.2 decides. Verify the draft names Reelsberry's edge. {no-behavior: a decision to draft}
- [ ] 4.5 Split hosting as 1.3 decides, with one Stripe client in payments. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.6 Make studio naming product configuration (after 1.5) and migrate the salt (after 1.1). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.7 Keep one clock, one env reader and one health plug. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 4.8 Add the tenant-database drainer and the response cache (after 1.9). Verify the drafts pass `mix openspec.check`. {no-behavior: a decision to draft}

## 5. Gates

- [ ] 5.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs} {tier: standard}
