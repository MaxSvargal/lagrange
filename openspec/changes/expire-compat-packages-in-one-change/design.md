## Context

Each package split left a compatibility package, so that products kept
compiling. One has a date and no product that depends on it. The other has
no date. Every piece of a clean removal already exists: the upgrader, the pin
bump task and the canary. The change only orders them so that removal
happens in one change.

Grounding against the code found more that reads `lagrange_platform` than
the proposal lists:

- Four package configs import `../../lagrange_platform/config/config.exs`:
  `lagrange_engine/config/test_with_platform.exs`,
  `lagrange_model_access/config/config.exs`,
  `lagrange_observability/config/config.exs` and
  `lagrange_web_kit/config/config.exs`. That file holds three
  `import_config` lines, for the kernel, billing and storage configs.
  `lagrange_kernel/test/lagrange/product/wiring_test.exs:69` names the same
  path in a fixture.
- `ops/lib/package_tests.ex`, the `@dirs` of
  `ops/test/promoted/quarantine_seed_flips_and_key_the_studio_world/quarantine_rows_test.exs`
  and the `lagrange_platform` row of `ops/baselines/boundary_opt_outs.tsv`
  name the package directory.
- `otp_app: :lagrange_platform` on billing and tenancy resources, every
  `config :lagrange_platform` key, `:lagrange_platform` in
  `ops/lib/test_put_env.ex` and `Lagrange.PlatformMigrations` name the
  configuration application, not the Mix package. They stay.

## Decisions

- **One change removes the package.** Ship the rewrite, upgrade the
  canary products, run the canary, then delete. Alternative: ship the
  upgrader now and delete after the date. That keeps a second release on
  the compatibility path, and nobody owns the follow-up, so it is
  rejected.
- **The rewrite lives in `lagrange_kernel.upgrade`.** That upgrader
  already moves products across the kernel's renames, and its moduledoc
  already covers a `config :lagrange_platform` key it drops
  (`lagrange_kernel.upgrade.ex:8`). Alternative: a new
  `lagrange_platform.upgrade`. It would be deleted together with its
  package, which breaks an upgrade across that ref, so it is rejected.
- **The step is one function over a replacement table.**
  `Lagrange.Product.Upgrade` gains one step that reads `mix.exs` and
  `apps/*/mix.exs` and maps `lagrange_platform` to `lagrange_kernel`,
  `lagrange_billing`, `lagrange_storage` and `lagrange_resource`. Each package the file does not list
  gets a copy of the removed line with the package name replaced in its
  atom and in its `path:` expression. That copy is how a new line takes the
  product's options and path style (`platform/FR-125`): axonn writes
  `"#{@lagrange}/packages/<name>"` and reelsberry `lagrange("<name>")`, and
  both keep their form. Igniter's own `--dry-run` prints the diff and
  writes nothing (`platform/FR-125/S3`).
- **The step is keyed to the commit that lands the rewrite.** The table in
  `Mix.Tasks.LagrangeKernel.Upgrade` keys each step to a framework commit,
  added once that commit exists, as the earlier steps were. Every product
  pinned before it crosses it on its next upgrade. The rewrite names only
  packages that exist before and after the deletion, so an upgraded product
  builds on either side.
- **Decided while implementing: the step is `@doc false`.** Its sibling
  `gate_restated_deps/1` is too; the task's moduledoc describes it, and a
  documented function only the task calls trips the surface check.
- **Decided while implementing: S3 is tested through Igniter's dry run.**
  Off a terminal, Igniter turns `--dry-run` into `--yes`, which writes
  nothing and also prints no diff. The test composes `lagrange_kernel.upgrade`
  and calls `Igniter.do_or_dry_run/2` with `dry_run: true`, as a terminal
  run does.
- **Add only what is missing.** A product that lists a package keeps its
  line and options.
- **The tests move to `lagrange_web_kit`, not to the kernel.** Grounding
  corrected the first draft here. `lagrange_billing` and `lagrange_storage`
  depend on `lagrange_kernel`, so the kernel cannot name them even
  `only: :test`: Mix refuses to load the root project a second time as a
  dependency of its own dependency (checked on two scratch Mix projects,
  `a` test-depending on `b` that depends on `a`). `lagrange_web_kit`
  already depends on all three, its `test_helper.exs` already starts
  object storage and loads the billing and storage migrations, and it
  already tests the export download
  (`test/lagrange_web/controllers/export_controller_test.exs`). The files
  keep their paths under `test/`.
- **Decided while implementing: task 3.1's oracle does not hold.**
  Every billing resource is `kept` (`tenancy/FR-014`), so none is in the
  export, and `Lagrange.Billing.TenantLifecycle` implements only `plan` and
  `offboarding`. Dropping it from the moved test's participants leaves all
  13 export tests green. The move changes no behaviour, so the task carries
  a `no-behavior` marker. Dropping `Lagrange.Storage.TenantLifecycle`
  instead fails `tenancy/FR-031/S3` and `S4` in `lagrange_web_kit`, which
  shows the moved tests still reach storage there.
- **Each config import becomes the three it held.** The four importers
  name the kernel, billing and storage config files directly. Alternative:
  move the file into the kernel. The kernel would then name billing and
  storage paths, which sit beside it and depend on it, so it is rejected.
- **Decided while implementing: task 3.2's oracle does not hold either.**
  `LagrangeTestKit.start_platform/1`'s `objects:` option fills the object
  store's connection from its own defaults, so `lagrange_web_kit`'s whole
  suite (317 tests) stays green without the storage import. The imports
  stay as the design states, three for the one they replace. Dropping the
  kernel import instead stops every web kit test with `:repo under
  :lagrange_kernel is not set`.
- **Decided while implementing: three grep hits stay after the deletion.**
  Task 3.3's `git grep` still finds the upgrader's test fixture, which
  must name the removed line to rewrite it, the kernel's CHANGELOG entry
  announcing the removal, and `lagrange_site`'s CHANGELOG, which records
  where `LagrangeFonts.*` came from. A CHANGELOG is history and is not
  rewritten. The kernel's and model access's READMEs no longer name
  `lagrange_platform`.
- **reelsberry gets `lagrange_billing`.** It resolves the first open
  question. reelsberry leaves billing out of its product
  (`apps/reelsberry/lib/reelsberry/product.ex:18`, `leaves_out([Lagrange.Billing.Extension])`),
  so it compiles billing today through `lagrange_platform` and does not run
  it. The rule adds what the product reached before, so it keeps
  compiling. Dropping the line is the owner's call afterwards.
- **The other 2026-12-31 deprecations stay out.** It resolves the second
  open question: the existing report covers them, as the proposal's
  Non-Goals say.
- **Decided while merging: `platform/FR-008` follows the deletion.** The
  living spec names `packages/lagrange_platform` as the home of the `:l1`
  contexts, and `spec refs` fails once the directory is gone. The change's
  delta modifies the requirement to name `lagrange_kernel`,
  `lagrange_billing`, `lagrange_storage` and `lagrange_resource`, and
  keeps its scenario ids. `spec refs` reads only `openspec/specs`, so
  until the archive the name takes a row in
  `ops/baselines/spec_refs.baseline` under this change, as
  `register-billing-as-an-extension` did for a planned name. The archive
  syncs the delta, the row turns stale, and the archive removes it.
  Alternative: a REMOVED delta. The `:l1` contexts still need a home
  below the engine, so it is rejected.
- **`lagrange_platform.install` stays.** The task lives in the kernel and
  runs `lagrange_kernel.install`; it needs no `lagrange_platform` package.
  `remove-confusing-names` owns its rename.

## Reuse record

- `Mix.Tasks.LagrangeKernel.Upgrade` and `Lagrange.Product.Upgrade`: an
  Igniter rewrite over `mix.exs`, its `run/5` step table and the
  `--dry-run` path.
- `Mix.Tasks.Lagrange.Upgrade`: its per-package upgrader dispatch
  (`platform/FR-075`).
- `mix lagrange.canary` and `ops/canary.exs`: the proof that both products
  build.
- `lagrange_web_kit`'s test setup: billing and storage migrations and the
  object store, already started.
- `forbid-restating-lagrange-deps`: after the rewrite, its check sees no
  restated kernel line, because the product names the kernel directly.

## Risks / Trade-offs

- **A product not in the canary.** It finds out at its next bump.
  Mitigation: the upgrader does the edit, and a hand bump fails to resolve
  `lagrange_platform` with a clear Mix error.
- **The canary reads each product's `main`.** The products' upgraded
  `mix.exs` must reach their `main` before the deletion lands, so the
  product step is attended and sits between the upgrader and the deletion.
- **Collision with `remove-confusing-names`.** Its task 1.1 also removes
  `lagrange_fonts`. Whichever change lands first does it; the other drops
  that part of its task.

## Deferred

Cut by the owner's simplification review (2026-11-05).

- **`testing/FR-947`, a package's removal date in the deprecation report.**
  Only `lagrange_fonts` and `lagrange_platform` carry a deprecated or
  compatibility description (`packages/*/mix.exs:16`), and this change
  deletes both, so the report would name only packages already gone.
  Build it when a package split leaves a new compatibility package that
  outlives the change that split it.
- **The `lagrange_fonts` to `lagrange_site` upgrader step.** No product
  depends on `lagrange_fonts`: neither axonn's nor reelsberry's `mix.exs`
  names it. The package is deleted in task 3.3 without a rewrite. Build
  the step if a product that names it turns up before the deletion lands.

## Open Questions

None. Both draft questions are resolved under Decisions.
