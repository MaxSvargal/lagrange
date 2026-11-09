## Why

Five files in axonn's `apps/axonn/dev/` serve a rule or a behaviour the
platform owns. Each belongs to a different package:

- `migrations.check` enforces `deployment/FR-072` and `FR-090` with
  `Lagrange.Hosting.Publish.MigrationClassifier`. Every product ships
  migrations (Reelsberry has six, RESHER its own), but only axonn builds
  `lagrange_hosting`, so no other product can run the check.
- `lint.template_comments` guards the comments in `lagrange_gen`'s
  `priv/base`, which the platform owns and edits, while only axonn's gate
  runs it.
- The tier table check enforces `testing/FR-031/S4` against
  `LagrangeTestKit.Tiers`. Lagrange's own `docs/agents/testing.md` holds a
  tier table that no Lagrange gate compares with the registry.
- `docs.reads` counts how often Claude Code sessions read each agent doc,
  the measure behind `verification/FR-056`'s byte ceilings. Nothing in it is
  axonn's but two paths.
- `Lagrange.Hosting.Sandboxes` declares `fail_next_releases/3`, which "only
  a configured double can" serve, and ships no double; axonn wrote one.

Design D1 of `move-the-openspec-process-tasks-into-gatehouse-openspec`
holds the verdict for every file of axonn's `dev/`. This change takes the
rows marked "third draft". It comes last because its reuse is uneven:
the migration check serves every product, the double serves one.

## What Changes

- The migration classifier moves to `lagrange_kernel`, and
  `mix lagrange.migrations.check` runs it over a product's migrations.
  `lagrange_hosting` keeps a deprecated delegate for one release.
- `lagrange_gen` ships `mix lagrange_gen.check_comments`, and Lagrange's
  precommit runs it over `priv/base`.
- `lagrange_test_kit` ships `mix lagrange_test_kit.tier_table`, with
  `--write`, and Lagrange's `openspec_check` list runs it.
- `gatehouse` ships `mix gatehouse.docs_reads`.
- `lagrange_hosting` ships `Lagrange.Hosting.Sandboxes.Fake` under
  `dev/fakes`, as `lagrange_engine` ships its fakes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the migration check runs in any product.
- `platform`: the base template's comment check ships with `lagrange_gen`.
- `verification`: the doc read count runs in any repository.
- `hosting`: the sandboxes double ships with the package.

## Impact

- `packages/lagrange_kernel`: the classifier and one Mix task.
- `packages/lagrange_hosting`: a delegate, `dev/fakes`, `elixirc_paths`.
- `packages/lagrange_gen`, `packages/lagrange_test_kit`,
  `packages/gatehouse`: one Mix task each.
- Lagrange `ops/lib/gates.ex`.
- axonn: its copies go in its change `move-dev-tooling-to-the-platform`.

## Consumers

- axonn: `apps/axonn/dev/mix_tasks/migrations.check.ex` and the four other
  files run in its gates and tests today.
- Lagrange: its own packages' migrations, `priv/base` and tier table get
  the checks it specifies.
- Reelsberry: gains the migration check over its six migrations, the tier
  table check and the read count.
- RESHER: gains the migration check and the read count when it adopts the
  kernel and `gatehouse`.

Cost: five moves (892 lines) and a classifier that changes package, with
a delegate for one release.
Escape hatch: every task is opt-in by a gate entry, and the double is one
`config :lagrange_hosting, Lagrange.Hosting.Sandboxes, impl:` line a
product may point elsewhere.
