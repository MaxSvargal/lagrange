## Context

- `lagrange_admin_kit` is one Phoenix app: `LagrangeAdminKit.Endpoint`,
  `LagrangeAdminKit.Router`, operator sign-in, `LagrangeAdminWeb.Pages`
  (the page registry, `admin-console/FR-058`, `FR-059`),
  `LagrangeAdminWeb.LiveResource` over AshBackpex, and the pages under
  `lib/lagrange_admin_web/live/`. It defines no Ash resource.
- Axonn's `apps/axonn_admin` depends on it by path, sets
  `config :lagrange_admin_kit, endpoint: AxonnAdminWeb.Endpoint`, and
  declares its own pages with `use LagrangeAdminWeb.LiveResource`
  (`template_live.ex`, a test support module).
- `LagrangeGen.RecordPages` is called by `LagrangeGen.Build` (`path/1`,
  `files/4`), `LagrangeGen.Mounts` (`on_record?/1`) and, in Axonn, by
  `Axonn.Build.AppPlan` (`routed/2`, `linked/2`) and the design
  materializer (`path/1`, `on_record?/1`). `LagrangeGen.Traits` marks a
  host entity `record_page` for the pipeline, notes and attachment
  traits; `LagrangeGen.PageController` resolves record page paths.

## Evidence (MEASURED 2026-11-24, origin/main 526adf831)

Added by the package-boundary review of 2026-11-24 (`draft/rv-surface-1124`):
what else leaves the platform with the admin kit and the record pages.

- Size: `packages/lagrange_admin_kit` is 13,235 `lib` lines in 100 files
  and 5,505 test lines; its largest modules are
  `lib/lagrange_admin_web/live/agent_profile_live.ex` (1,021 lines) and
  `lib/lagrange_admin_web/live/run_live/page.ex` (837).
- Compile coupling: 84 of the 286 rows of
  `ops/baselines/compile_connected.tsv` are the admin kit's, one or more
  per page, from `use LagrangeAdminWeb, :live_view` and the router
  (`lib/lagrange_admin_web.ex:108-114`). They go with the package.
- Reaches into other packages' unpublished modules (a file naming a module
  with no `public` or `extension` tier, counted once per file and module):
  14 into `lagrange_engine` (`Atlas.Context`, `Atlas.Live`,
  `Evals.Experiments`, `Evals.Replays` and their results), 13 untagged and
  2 internal into `lagrange_kernel` (`Operators.Audit`,
  `Operators.Permissions`, `Operators.Totp`, `Platform.Config`,
  `Operators.Changes.RevokeAccess`, `Tenancy.Validations.NotHouse`), 4 into
  `lagrange_model_access` (`Catalog`), and one each into
  `lagrange_billing` (`CreditPacks`) and `lagrange_observability`
  (`HostDrift`). Moving the kit into Axonn turns these into product reaches
  that `state-the-public-surface`'s tier ceiling counts, unless the move
  promotes or replaces them; Axonn's `mix gatehouse.tier` count should be
  read before and after its `own-the-admin-and-record-pages` lands.
- Surface: 15 `public` and 9 `extension` tags, 146 `api.snapshot` rows, and
  2 Boundary opt-outs (`ops/baselines/boundary_opt_outs.tsv`) that
  `declare-the-public-surface-in-one-place` would otherwise have to convert.
- `LagrangeGen.RecordPages` (`lagrange_gen/record_pages.ex`, 1,116 lines)
  holds two hand-spelled module names (`:906`, `:913`) that
  `derive-every-generated-module-name-in-one-place` leaves to this change.

## Decisions

### D1. The whole admin console moves, not only its page base

The owner's words cover the admin as a whole. Moving only
`LiveResource` and the registry would leave a platform app whose every
page is product-declared. Recommended: the package moves whole, and
`admin-console` leaves the platform's specs: this change removes
`FR-058` and `FR-059` now, and once the owner confirms D1, each other
`admin-console` requirement gets a REMOVED delta whose Migration names
`own-the-admin-and-record-pages`. Alternative: keep a generic admin
shell in the platform; rejected, it is the generalization the owner
declined.

### D2. Record pages: the generator stops writing them

Options:

1. **Stop writing them** (recommended). Axonn owns the record page
   writer and runs it in its build. `lagrange_gen` keeps
   `LagrangeGen.Traits` and `LagrangeGen.PageData`, which other
   generators use, and drops the record page step.
2. **Write once and forget.** The generator writes the page files on
   first generation and never reads or rewrites them. It keeps 1,116
   lines of page code in the platform for one product, which is what
   the owner questioned.

A plan from before the change may still mark an entity `record_page`.
`LagrangeGen.Plan` accepts the plan, ignores the mark and says so in
the generator's output; it never refuses the plan over it.

### D3. Axonn's change lands first

Axonn pins Lagrange by path. The Axonn change copies the code and drops
its calls into `LagrangeAdminWeb` and `LagrangeGen.RecordPages`; only
then do this change's deletions run, so Axonn compiles at every step.

## Reuse record

- Axonn's `apps/axonn_admin`, which already mounts the admin console.
- `LagrangeGen.Traits` and `LagrangeGen.PageData` stay for the other
  generators.
- Considered and not used: a hex release of `lagrange_admin_kit` that
  Axonn pins. It keeps the package's upkeep in the platform.

## Enforcement

- `mix precommit` and `mix prepush` stop compiling a package that no
  longer exists; `package_surface` keeps any package from naming
  `LagrangeAdminWeb`.
- The generator's plan test (task 2.1) for the ignored `record_page`
  mark.

## Risks / Trade-offs

- [Axonn diverges] once it owns the admin; that is the intent.
- [A product other than Axonn wants an admin] It writes its own, or
  copies Axonn's.

## Migration Plan

1. Axonn: `own-the-admin-and-record-pages` lands.
2. Lagrange: tasks 1.1 to 3.1.

## Open Questions

- Q1. Does the whole `admin-console` capability leave (D1)?
  Recommended: yes.
- Q2. Do the web kit's own pages (sign-in, organizations, invitations,
  settings) leave too? Recommended: no for sign-in, organizations and
  invitations, which every product mounts; settings pages a separate
  question after this change.
