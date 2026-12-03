## Context

See proposal.md, Why. Axonn pins Lagrange `d17f6014d`; the comparison below is against `origin/main` `e0e5e1e19`. "A / L" counts lines only Axonn has and lines only Lagrange has.

### Diff evidence

| Axonn `ops/lib/` | Lines | Lagrange counterpart (lines) | A / L | Behaviour that differs | Wins |
|---|---|---|---|---|---|
| `gates.ex` | 688 | `ops/lib/gates.ex` (762) | 389 / 463 | Lagrange only: step classes `@classes` (`FR-1116`), `Ops.Gates.Guard` (`FR-1117`, 61 lines), `preset_skips`. Axonn only: `framework/1` (first `upstream:` root), the `nightly` table, its product steps. Axonn runs none of `text`, `readonly`, `registries`, `deprecations`, `doc_links`, `prompt_names`. | Lagrange's engine; Axonn keeps its product steps |
| `gates/runs.ex` | 441 | `ops/lib/gates/runs.ex` (352) | 338 / 249 | `repoint` identical. `gate_answers`: Axonn merges each upstream `packages/*` index, Lagrange's `GateAnswers.main/3` has none. `lower_hygiene`: Axonn wraps its own `TestHygiene`, Lagrange calls `Gatehouse.SourceRules.TestHygiene`. Axonn-only `judge_lanes`, `merge_check`, `lock_audit` (B's change), `canvas_editor_tests`, `gettext_extracted` (product). | Axonn on upstream answers (`FR-1197`); Lagrange on hygiene |
| `lanes.ex` | 311 | `ops/lib/lanes.ex` (631) | 153 / 473 | `due_tier`: Axonn keys on the Elixir closure only; Lagrange also keys on `inputs:` (`FR-1041`), merges runs per input group and skips tiers whose `probe:` says no. Axonn-only: machine-global partition folding and `docker_memory` sizing. Lagrange-only: `prepare_deps`, `seed_builds`, `seed_template`, `db_connections`, kit `preflight`. | Lagrange on `due_tier`; Axonn's partitioning moves (`FR-1198`) |
| `diff_scope.ex` | 181 | `ops/lib/diff_scope.ex` (85) + `Gatehouse.Planner.Diff` (90) | 127 / 31 | Axonn's `format`, `shellcheck`, `test_put_env`, `ash_codegen` rows match on `apps/` regexes; `Planner.Diff` triggers on `.formatter.exs`, `.shellcheckrc`, `ash_codegen: [projects:]`. `gate_answers` row identical but for the root. `gettext` keyed on `apps/axonn_web`. | Lagrange; `gate_answers` and `gettext` rows join `Planner.Diff` with roots from config |
| `layers.ex` | 219 | `ops/lib/layers.ex` (201) | 44 / 26 | Axonn re-roots `packages/` under the framework checkout and so re-declares Lagrange's layers in its own `ops/layers.exs`; Lagrange has fixed `@globs` and a `reaches:` table. Exports: Axonn uses `Graph.Contexts.exports` plus Ash domains; Lagrange parses domains from source. | Merge: Axonn's upstream reading, Lagrange's `reaches:` |
| `reference_layers.ex` | 178 | same (177) | 3 / 2 | `module_layer`: Axonn `Lagrange.* → :l1`, `Axonn.<ctx>` by `contexts.exs`; Lagrange `root in ~w(Axonn Lagrange)` by `contexts.exs`, which names a product in the framework and returns nil for a framework module a product does not list. | Axonn's semantics, made config (`FR-1195`) |
| `test_put_env.ex` | 188 | same (190) | 30 / 32 | Lagrange adds the `Application.put_all_env` finding and project detection from `mix.exs` deps. Axonn hard-codes 16 `@os_env_sites` and `:axonn*` atoms. | Lagrange; sites and atoms move to `.gatehouse.exs` |
| `checks.ex` | 68 | same (56) | 13 / 1 | Axonn adds `Ops.JourneyActs.Check`, a product check. | Lagrange; the product check stays a `{name, check}` step |
| `package_tests.ex` | 38 | same (180) | 2 / 144 | Axonn's is only the `:sleep` row over `SuiteChecks`; Lagrange's adds `:app_refs` and `:vocabulary`, and its `@app_ref` names `Axonn*`. | The `:sleep` row is `testing/FR-053`, shipped as `LagrangeGen.TestHygiene.Check`; Axonn's file goes (B's change). Lagrange's `@app_ref` loses the product name |
| `gates/source_rules.ex` | 43 | same (43) | 4 / 4 | Module list only. | Product lists its modules in `.gatehouse.exs` |
| `gates/source_rules/core.ex` | 176 | same path (359) | 12 / 195 | Different rule sets under one name. Axonn's are consumer rules over product source (repository writers, metering, webauthn, http, prose, tracing, runtime atoms, pipeline readers, an `Axonn.Application` boot check); Lagrange's are package rules. | Axonn's consumer subset becomes a kit rule module configured by `source_rules: [lib:]` (`FR-1136`) |
| `mix/tasks/ops.layers.ex`, `ops.reference_layers.ex` | 70, 46 | same (71, 46) | 2 / 3, 2 / 2 | Doc text only. | Either; they become `gatehouse.*` |

Declaration files keep one format on both sides (`Code.eval_file`). Lagrange adds `rank:` in `contexts.exs`, `reaches:` in `layers.exs`, and `inputs:`, `preflight:` and `lane: {:tiers, …}` in `tiers.exs`. Axonn's `ops/layers.exs` (85 lines) re-declares the framework's packages; `ops/tiers.exs` uses `lane: :own` and `{:report, :quarantined}`, and its `{:gate, ["apps/axonn"]}` tiers have no `inputs:`, on which today's `LagrangeTestKit.Lanes.gate/2` raises.

## Goals / Non-Goals

**Goals:** a product's `ops/` holds `contexts.exs`, `layers.exs`, `seams.exs`, `tiers.exs`, baselines and product-only checks; the engine reading them is gatehouse's or the kit's.

**Non-Goals:** a new configuration format, or any change to what a moved check reports beyond `FR-1196`.

## Decisions

### D1. The scheduler and guard become gatehouse's

A step's class is the `class` its check declares (`verification/FR-1315` of `rebuild-the-gates-on-one-check-kernel`); this change moves `Ops.Gates.Guard` unchanged as `Gatehouse.Gates.Guard` and makes the engine apply classes and the guard to a project with no gate module of its own. Rejected: keeping `@classes` as a map in each gate module, which is the copy this change removes.

### D2. Layers read two declarations

`Gatehouse.Layers` reads the framework's `ops/layers.exs` from the dependency path of the first `upstream:` root, and the project's own. Rows from the framework keep its `reaches:`. A product row naming a framework path is ignored with a warning; `flag-a-product-copy-of-the-framework` makes it a finding. Rejected: copying the framework's rows into the product at install, which drifts at the next pin.

### D3. `module_layer` is config

`graph: [framework_roots: [Lagrange], product_root: MyApp]`. A module under a framework root is `:l1`, under the product root it takes its context's layer from `contexts.exs`, and any other module is external. Lagrange's own `.gatehouse.exs` sets `product_root: nil`, and its package layers come from its own declaration.

### D4. Tier tolerance

`LagrangeTestKit.Lanes.gate/2` treats a missing `inputs:` as the closure of the tier's test files and records a warning the brief prints. This follows the user rule: a defect the platform can tolerate is logged, not fatal.

### D5. Serial partitions

`LagrangeTestKit.Lanes` gains `serial: [split:, bound:, server_size:]` in `.gatehouse.exs` `tests:`. `docker_memory/2` moves as is. The split name is the product's (Axonn: `machine_global`), and the lane names derive from it, so no lane name is fixed in the kit.

### D6. Enforcement

Each requirement's scenario has a test in `proposed/contract.yaml`. `testing/FR-1136/S2` already fails a shipped rule naming a product; it covers the moved `test_put_env` and `source_rules/core` subset. The no-product-name check is extended to `Gatehouse.ReferenceLayers` by task 2.2.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Gatehouse.Steps.preset/2`, `Planner.Diff`, `LagrangeTestKit.Lanes`, `LagrangeTestKit.Tiers` (`ship-a-product-gate-preset`) | Adopted; extended, not copied |
| `Gatehouse.Graph`, `Gatehouse.Graph.Contexts.exports`, `Gatehouse.Graph.Migrations` | Adopted for layer exports |
| `Gatehouse.SourceRules.TestHygiene` | Adopted; Axonn's wrapper goes, its `polls` rows become `hygiene: [keep_rows:]` |
| `Gatehouse.Budget` | Adopted for lane sizing; partitions fold before it |
| Lagrange `GateAnswers.main/3` (`lagrange_engine`) | Extended with upstream roots |
| A shared `ops` package | Rejected, as in `keep-one-copy-of-the-tooling` D1: it would be gatehouse under a worse name |

## Risks / Trade-offs

- [Axonn's gate turns red on preset steps it never ran] → It adopts the engine with `skip:` reasons per red step (`FR-1132`), and each skip is listed by `gatehouse.brief --gates`.
- [The merged layer engine reads the framework checkout path] → It reads the dependency path Mix reports, which is the same for a path and a hex dependency.
- [Two changes edit Axonn's `gates.ex`] → this change's task 5.1 starts after `move-the-suite-ledgers-into-gatehouse` task 4.1 has landed; the Lagrange tasks of both run in parallel.

## Migration Plan

1. Lagrange: move the engine with `ops/` as its first user; `mix prepush` stays green.
2. Axonn, after the pin: switch `.gatehouse.exs` to `preset: :product`, name `Gatehouse.Gate` only for its product steps, set `graph:` roots and `tests: [serial:]`, delete the copied files and the framework rows of `ops/layers.exs`, add `inputs:` to its gate tiers.
3. Reelsberry: `graph:` roots only.
4. Rollback: re-pin; Axonn's copies come back from git.
