## Context

`Gatehouse.OpenSpec.ScenarioSkeleton` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_skeleton.ex:1`) renders one failing test and the task `mix gatehouse.openspec.scenario_skeleton` only prints it. `mix gatehouse.openspec.id_next` reserves ids through `Gatehouse.OpenSpec.IdNext.reserve/4` (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.id_next.ex:60`). Nothing writes the surrounding files.

## Evidence

- `git log --since=14.days --diff-filter=A --name-only` on `main` `d5847eede` (2026-11-28), counted with `sort -u | wc -l` per path pattern: `^openspec/changes/[^/]+/proposal.md$` 492; `loop_host/tasks/` 19; `loop_host/templates/` 26; `lagrange_host/test/loop_host.*_test.exs` 48, of them `loop_host_lane_gate.*_test.exs` 14; `loop/steward/` 5 and `test/lagrange/loop/steward.*_test.exs` 5; `source_rules/[a-z_]+.ex` 2 and `source_rules/.*_test.exs` 4.
- The shapes are as hand-written as they look: `packages/gatehouse/lib/gatehouse/source_rules/bespoke_date.ex:1` and its test `packages/gatehouse/test/gatehouse/source_rules/bespoke_date_test.exs:1` share the `put`/`findings` fixture header any new rule repeats; `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:1` fixes the entry keys (`id action repo trigger limits`); `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:1` is the header the 14 lane-gate tests start from; `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/seat_prune.yml:1` is a task with its units.
- Source rules and steward modules are the rarest shapes (2 and 5); they are included because the brief names them and each has a fixed header, but the change, host-task and gate-test shapes carry the count.

## Goals / Non-Goals

Goals: a lane starts each of the five shapes from one command. Non-goals: the proposal's.

## Decisions

- **D1. One writer, five plans.** `Gatehouse.OpenSpec.Gen` writes; each shape module only plans `{files, left, spec}`. A plan is pure data, so tests read it without a repository.
- **D2. New files only.** A generator that edited `lagrange-lane-gate`, `main.yml` or the policy would touch guarded or shared files; it prints the line instead.
- **D3. Every stub fails by `flunk("body not written: ID/S1")`**, so a generated shape cannot reach the gate green unfilled.
- **D4. Ids from `IdNext.reserve/4`**, never by hand; an `:ids` option exists for tests only.

## Risks / Trade-offs

- [Generated text drifts from the hand-written shape] -> the stubs name only the fixed header; the body is left to write.
