## Context

See proposal.md, Why. Verified facts:

- **Steps.** `Gatehouse.Steps` has the built-ins `compile`, `deps.unlock`, `format`, `quarantine`, `graph`, `test.affected`, `doc_rules`, `codemap`, `complexity`, `deprecations`, `deps.audit`, `registries`, `connection`, `tier`, `ash_codegen`, `sobelow`, `source_rules`, `text`, `doc_links`, `prompt_names`, `readonly`, `test_integrity`, `usage_rules` and `dead_paths`, plus `{name, check}`. `defaults(:precommit)` is `compile`, `deps.unlock`, `format` and `quarantine`, and `defaults(:prepush)` adds `test.affected`.
- **Planner and lanes.** `Gatehouse.Planner` is a behaviour with `plan(scope, changed)`, and only `Planner.Whole` ships. `Gatehouse.Tests.Lanes.Table` is a behaviour (`base_lanes/0`, `split/1`, `prepare/2`, `compiled/1`), and none ships.
- **Lagrange's own gates.** `ops/lib/gates.ex` declares `shellcheck` (line 473). `ops/lib/diff_scope.ex` plans `format`, `shellcheck`, `package_tests`, `gate_answers`, `test_put_env`, `ash_codegen`, `boundary.packages` and `doc_links`. `ops/lib/tier_lanes.ex` derives lanes from `LagrangeTestKit.Tiers.Generic` and `Ops.Tiers`.
- **Tiers.** `LagrangeTestKit.Tiers.all/0` is `@doc false` in a `tier: :internal` module, and hard-codes `Ops.Tiers` and `ops/tiers.exs`.
- **Install.** `mix gatehouse.install` adds `gatehouse.githooks` and the merge driver to `mix setup`. It does not touch `.claude/settings.json`. `Gatehouse.OpenSpec.HooksCheck` reads a plugin's hooks only when the settings enable it.
- **Axonn's forks.** Name mentions per file (`axonn` or `studio`):

  | file | lines | mentions |
  |---|---|---|
  | `source_rules/platform_mechanics.ex` | 528 | 0 |
  | `product_rules/adapter_readers.ex` | 159 | 0 |
  | `product_rules/consumption_rows.ex` | 73 | 0 |
  | `product_rules/form_recovery.ex` | 71 | 0 |
  | `merge_check.ex` | 171 | 0 |
  | `main_failures.ex` | 99 | 0 |
  | `context_exports.ex` | 26 | 0 |
  | `product_rules/platform_reads.ex` | 135 | 33 |
  | `product_rules/journey_waits.ex` | 78 | 12 |
  | `product_rules/web.ex` | 463 | 39 |
  | `test_put_env.ex` | 188 | 19 |

  Several of those mentions are paths such as `apps/axonn/`, which become configuration.

## Goals / Non-Goals

**Goals:** a product's `.gatehouse.exs` says `preset: :product`, and its `ops/` holds only rules about its own domain.

**Non-Goals:** changing a step's behaviour, or making the preset cover Lagrange's monorepo steps (`package_tests`, `boundary.packages`, `gate_answers`, the canary).

## Decisions

### D1. `preset:` expands to step lists the project extends

`Gatehouse.Steps.preset(:product, gate)` returns the preset list for `:precommit`, `:prepush` and `:openspec_check`.

- **precommit:** `compile`, `deps.unlock`, `format`, `quarantine`, `graph`, `tier`, `source_rules`, `text`, `readonly`, `registries`, `test_integrity`, `deprecations`, `doc_links` and `shellcheck`.
- **prepush:** precommit's steps, plus `connection`, `sobelow`, `deps.audit` and `test.affected`.
- **openspec_check:** `gatehouse_openspec`'s checks, when it is loaded.

The config reader appends the project's listed steps and removes `skip:` entries. Each skip needs a reason, which `mix gatehouse.brief --gates` prints.

Alternative rejected: a preset module the product `use`s. Data is enough, and a macro would hide the list from `gatehouse.brief`.

### D2. `shellcheck` moves into gatehouse as it is

The step runs `shellcheck -S warning` on the planner's files, and on every tracked `.sh` file when run whole. A missing binary fails with an install hint rather than passing. Lagrange's `ops/lib/gates.ex` then calls `step(:shellcheck)`.

### D3. `Planner.Diff` takes the generic rows of `Ops.DiffScope`

The rows are `format`, `shellcheck`, `test_put_env`, `ash_codegen` and `doc_links`, with the same rules for when each runs whole. `Ops.DiffScope` keeps `package_tests`, `gate_answers` and `boundary.packages`, and delegates the rest to `Planner.Diff`.

### D4. Lanes come from the tier registry

`LagrangeTestKit.Lanes` implements `Lanes.Table`:
- one base lane per app's contract;
- tier lanes from `Tiers.all/0`;
- `split/1` from each tier's `runs_in`.

It pins no `at_once` or partition count, so `Gatehouse.Budget` sizes them.

`Tiers.all/0` becomes public and documented (`tier: :public`). It reads the product tier file from `.gatehouse.exs` `tests: [tiers: path]`, defaulting to `ops/tiers.exs`, and the module from that file's `defmodule`.

### D5. Rules split by what they know

- **Rules about framework usage go to `lagrange_test_kit`.** Gatehouse names no framework, and these rules read Lagrange APIs: how platform state is read, adapter readers, consumption rows, host environment reads, form recovery, journey waits and smoke files.
- **Rules about Elixir projects in general go to gatehouse.** These are source `core`, `test_put_env`, `merge_check`, `main_failures`, `migration_layers` and `context_exports`.
- **Each rule's paths, roots and allow-lists move into `.gatehouse.exs`** under its rule name. A product name in a moved file fails the moved file's own test.

The preset enables the test-kit rules through `source_rules: [modules:]` when `lagrange_test_kit` is a dependency.

Task 4.1 classifies each module before it moves. A rule that turns out to check product concepts stays in the product, and the report names it.

### D6. Install enables the plugin

`mix gatehouse.install` adds `gatehouse_openspec`'s plugin to `enabledPlugins` in `.claude/settings.json` when the dependency is present. It leaves an existing entry alone.

### Reuse record

- `Gatehouse.Steps.step/1`, `Gatehouse.Planner`, `Gatehouse.Tests.Lanes.Table` and `Gatehouse.Budget`: implemented, not re-specified.
- Lagrange's `Ops.DiffScope`, `Ops.TierLanes` and `ops/lib/gates.ex` shellcheck: the source of the moved code.
- `gatehouse.install`'s Igniter pipeline: extended by one settings edit.

### Enforcement

Each scenario has its test in `contract.yaml`. The moved rules keep their tests, which move with them.

## Risks / Trade-offs

- [A preset step fails a product on its first run] → `skip:` with a reason lets the product adopt the preset step by step. `gatehouse.brief --gates` lists every skip, so none is silent.
- [Moved rules lose Axonn-specific allow-list rows] → The rows move into Axonn's `.gatehouse.exs`, and the rule's test asserts that a fixture allow-list is honoured.

## Migration Plan

1. Land the preset with Lagrange's own `ops/` as its first user, so `mix prepush` on Lagrange runs the same steps.
2. Axonn takes the pin and switches `.gatehouse.exs` to the preset, with skips for any red step. It deletes the forks and burns the skips down in follow-up changes.
3. Rollback: re-pin. Axonn's forks are restored from git.

## Product Mix tasks in the gate list

For testing/FR-1132 a product can add an existing task directly to a gate.
The entry `{:catalog, {:mix, ["catalog.check", "--strict"]}, needs: ["compile"]}`
builds one `Gatehouse.Step`. The first string names a Mix task. The remaining
strings precede the arguments from the planner. `Gatehouse.Steps.task/2` reruns
it and handles umbrella tasks. A task failure must also fail the standalone
`mix gatehouse.step catalog` command with the same diagnostic. A step with no
`paths:` keeps whole-tree coverage. Set paths only after checking every input.
The task defines its runner and command. A second check module would send
standalone execution down a different path and is refused.
