## Why

Axonn's `ops/lib` still holds about 2,400 lines of gate engine copied from Lagrange's own `ops/lib` and edited since: `gates.ex` differs by 389/463 lines, `lanes.ex` by 153/473, `gates/runs.ex` by 338/249, `layers.ex` by 44/26, and `ReferenceLayers.module_layer` classes modules differently on each side. A fix made on one side does not reach the other. Axonn runs none of the preset steps `text`, `readonly`, `registries`, `deprecations`, `doc_links` and `prompt_names`. Its due-tier check also passes a tier as green after a non-Elixir input changed, because its copy predates `inputs:` (`testing/FR-1041`).

`ship-a-product-gate-preset` ships the preset, `Planner.Diff` and `LagrangeTestKit.Lanes`, and moves four rules. `keep-one-copy-of-the-tooling` D1 kept `gates.ex`, `lanes.ex` and `gates/runs.ex` per product as data. The diff evidence in design.md shows that most of each file is engine, not data. This change moves the engine, so the product keeps only its declarations.

## What Changes

- **Step classes and the run guard move into gatehouse** (`testing/FR-1193`). `Ops.Gates.Guard` (`testing/FR-1117`) becomes `Gatehouse.Gates.Guard`, and the engine applies the `:reads`/`:writes`/`:alone` step classes (`testing/FR-1116`) to a project with no gate module of its own. A step's class is the one its check declares (`verification/FR-1315` of the approved `rebuild-the-gates-on-one-check-kernel`), so no `@classes` map moves.
- **Layers come from the framework's declaration** (`testing/FR-1206`). `Ops.Layers` and `mix ops.layers` become `Gatehouse.Layers` and `mix gatehouse.layers`. The framework's package layers are read from the pinned dependency's `ops/layers.exs`, so a product's `ops/layers.exs` names only its own directories. The merged engine takes Axonn's upstream re-rooting and Lagrange's `reaches:` table.
- **Reference layers class modules by declared roots** (`testing/FR-1195`). `module_layer` reads `graph: [framework_roots:, product_root:]`. The framework's own copy, which names `Axonn`, goes.
- **A product tier without `inputs:` still runs** (`testing/FR-1196`). The kit keys such a tier on its Elixir closure and warns, instead of raising.
- **Gate answers reach the framework's pipelines** (`testing/FR-1197`). `GateAnswers.main/3` takes upstream roots, as Axonn's `gate_answers` step does.
- **Serial lanes are partitioned by container memory** (`testing/FR-1198`). Axonn's machine-global partition folding and `docker_memory` sizing move into `LagrangeTestKit.Lanes`, with the split name from config.
- **`test_put_env` and the gate-answers check move too.** `Ops.TestPutEnv` becomes the built-in step `test_put_env` with its sites and application atoms in `.gatehouse.exs`, and `Ops.GateAnswers.Check` joins `GateAnswers.main/3` in `lagrange_test_kit` (handed here by SCR-001 of `ship-a-product-gate-preset`).
- **Lagrange's `ops/lib` gets the same treatment.** Its `Ops.Gates` keeps only monorepo steps, and `ops/lib/{layers,reference_layers,test_put_env,checks}.ex` and the `ops.layers`/`ops.reference_layers` tasks go.
- **Axonn deletes its copies** after the pin: `ops/lib/{gates/runs,diff_scope,layers,reference_layers,test_put_env,checks,package_tests,gates/source_rules,gates/source_rules/core}.ex`, `ops/lib/mix/tasks/ops.*`, and most of `gates.ex` and `lanes.ex`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: a product's gate gets the framework's scheduler, guard, layer checks and lane sizing.

## Impact

- `gatehouse`: `Gatehouse.Gates` (classes, guard), new `Gatehouse.Layers` and `Gatehouse.ReferenceLayers` with their mix tasks, `graph:` config keys.
- `lagrange_test_kit`: `LagrangeTestKit.Lanes` (tolerant `inputs:`, serial partitions), `GateAnswers.main/3`.
- Lagrange `ops/`: `gates.ex`, `layers.ex`, `reference_layers.ex`, `test_put_env.ex`, `checks.ex`, `ops.*` tasks.
- Axonn `ops/` and Reelsberry's `.gatehouse.exs`, through their pins.

## Non-Goals

- The ledgers and repair tools (`merge_check`, `main_failures`, `golden_repair`, `migration_layers`, `escrow`, `generated_deps`): `move-the-suite-ledgers-into-gatehouse`.
- The preset itself, `Planner.Diff`, `shellcheck` and the four rules already moved: `ship-a-product-gate-preset`.
- The copy gate: `flag-a-product-copy-of-the-framework`.
- Axonn's product-only steps (`canvas_editor`, `design.lint`, `product_tests`, `assets.stale`, `vendor_tailwind`, `product_rules/{core,web,studio_timers}`, `Ops.JourneyActs.Check`). They stay as `{name, check}` steps in its gate.
- Changing what any moved check reports, beyond the tier tolerance of `FR-1196`.

## Assumptions

- Axonn's pin moves to a Lagrange release carrying `ship-a-product-gate-preset` before task 5.1 runs.
- A product's `ops/{contexts,layers,seams,tiers}.exs` keep their current format; only rows describing framework packages leave them.

## Consumers

- Axonn's `ops/lib/gates.ex`, `ops/lib/lanes.ex`, `ops/lib/gates/runs.ex`, `ops/lib/layers.ex` and `ops/lib/reference_layers.ex` run this engine today.
  Cost: two gatehouse modules and two tasks moved from Lagrange's `ops`, two config keys, two kit options.
  Escape hatch: a product's own `Gatehouse.Gate` module and `Lanes.Table` still win when `.gatehouse.exs` names them.
- Reelsberry starts on the same engine through its pin, with only declaration files in `ops/`.
