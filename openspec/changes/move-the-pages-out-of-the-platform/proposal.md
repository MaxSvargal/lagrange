## Why

The platform carries two page layers that only one product uses:

- **The admin console.** `packages/lagrange_admin_kit` (13,398 lib lines,
  5,471 test lines; MEASURED 2026-11-11, `git ls-files | xargs wc -l`)
  is the operator app: its endpoint, router, sign-in, layout, the pages
  under `lib/lagrange_admin_web/live/` (41 entries), the
  `LagrangeAdminWeb.LiveResource` base over AshBackpex and the page registry `LagrangeAdminWeb.Pages` (`admin-console/FR-058`,
  `FR-059`). Its only consumer is Axonn's `apps/axonn_admin`, which
  depends on it by path, mounts it and adds its own pages through
  `use LagrangeAdminWeb.LiveResource`. Reelsberry and RESHER do not
  depend on it (MEASURED 2026-11-11, `git grep lagrange_admin_kit` in
  each repository). It holds no Ash resource; operators, audit and the
  records it shows live in the platform packages and stay there.
- **Generated record pages.** `LagrangeGen.RecordPages` (1,116 lib
  lines, 200 test lines, no requirement) writes a `<Entity>RecordLive`
  page and its board and assigned views for each plan entity marked
  `record_page`, with their routes and navigation links. Its caller is
  Axonn: `Axonn.Build.AppPlan` and the design materializer call
  `routed/2`, `linked/2`, `path/1` and `on_record?/1`, and Axonn's
  planner prompt offers `"record_page": true`. Reelsberry depends on
  `lagrange_gen` at compile time only and writes no record page.

The owner decided on 2026-11-11, in chat (translated from Russian; the
repository holds English only):

> "The admin and AshBackpex are used only in axonn admin; they need no
> generalizing at all. Why are there pages in the platform at all?"

## What Changes

- **The admin console moves into Axonn.** Axonn's product change
  `own-the-admin-and-record-pages` copies `lagrange_admin_kit` into
  `apps/axonn_admin` and drops its dependency on the kit. Then this
  change deletes `packages/lagrange_admin_kit` and the platform's
  references to it, and removes the admin page registry
  (`admin-console/FR-058`, `FR-059`).
- **Record pages leave the generator.** The same Axonn change takes
  `LagrangeGen.RecordPages` into Axonn's build. Then `lagrange_gen`
  stops writing record pages: `LagrangeGen.RecordPages` and its calls
  in `LagrangeGen.Build` and `LagrangeGen.Mounts` are deleted. A plan
  that still marks `record_page` is accepted and the mark is ignored,
  with a note in the generator's output.

## Non-Goals

- The web kit's own pages: sign-in, organizations, invitations and the
  shell's settings pages. Every product signs people in through them;
  whether they also leave is an open question of the design.
- Operators, audit, effects and the other records the admin console
  shows. They are platform data and stay.
- Axonn's side. It is the product change `own-the-admin-and-record-pages`
  in the Axonn repository; this change names it and waits for it.

## Metric

- Platform lib lines that draw pages for one product: 14,514 today
  (admin kit 13,398, `LagrangeGen.RecordPages` 1,116); target 0.
- Packages that depend on AshBackpex: 1 today (`lagrange_admin_kit`,
  after `remove-the-record-screen`); target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `admin-console`: removes `admin-console/FR-058` and `FR-059`. Design D1
  proposes removing the whole capability once Axonn holds it.

## Impact

- `packages/lagrange_admin_kit`: deleted.
- `config/config.exs`, `ops/layers.exs`, `ops/lib/layers.ex`,
  `ops/baselines/` (`boundary_opt_outs.tsv`, `compile_connected.tsv`,
  `old_names.tsv`, `registries.baseline`), `docs/agents/conventions.md`,
  `mix.lock` (`backpex`, `ash_backpex`).
- `packages/lagrange_gen`: `record_pages.ex` and its test, `build.ex`,
  `mounts.ex`, `plan.ex` (its moduledoc), `traits.ex` (traits that set
  `record_page`), `page_controller.ex` (record page paths),
  `priv/recipes/*.json`, `api.snapshot`, `traits_test.exs`.
- Open changes that name the admin kit or record pages:
  `put-the-outbox-on-oban`, `split-the-core-from-the-agent-studio`,
  `let-extensions-contribute-routes-and-setup`,
  `generate-a-product-that-boots-from-its-declaration`,
  `fit-every-package-under-its-complexity-ceiling`,
  `state-the-public-surface`, `headless-platform-routes`,
  `give-the-owner-every-record-it-manages`.

## Consumers

- `packages/lagrange_gen/lib/lagrange_gen/build.ex`: writes no record
  page; a plan marking `record_page` builds with a note. Cost: none for
  a product that writes its own pages.
- Axonn: owns the admin console and record pages after its change
  `own-the-admin-and-record-pages` lands; that change lands first.
- Reelsberry: none. It mounts no admin page and writes no record page.
- RESHER: none. It depends on neither.

Cost: Axonn carries about 14,500 more lines it already depends on.
Escape hatch: until this change's deletions run, Axonn can keep its path dependency on the kit and `LagrangeGen.RecordPages`.
