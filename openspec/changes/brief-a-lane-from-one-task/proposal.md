## Why

A lane session that implements one task reads the whole change first:
`proposal.md`, `design.md`, every delta spec, `contract.yaml` and
`tasks.md`. Most of it is about other tasks. `mix gatehouse.brief
--change <id>` (`testing/FR-1036`) prints the contexts a change names,
not what one task cites, so it does not shorten that reading.

MEASURED 2026-11-14 (method in design.md, Evidence):

- `verify-and-sync-a-products-richer-ash-contract` holds 34,988 bytes
  of artifacts. Task 3.1 needs its own line, `verification/FR-1219` and
  design D3: 3,463 bytes (9.9%). Task 5.1 needs 2,693 bytes (7.7%).
- RESHER's change 10 holds 200,957 bytes of artifacts for 29 tasks.

So 90% to 92% of what a lane reads for one task is about other tasks,
in line with the 85% to 90% research had estimated. Each lane pays it
again for each task, and in the loop each task is its own session.

## What Changes

- **`mix gatehouse.brief --task <change> <task-id>`**
  (`testing/FR-1287`). It prints, in a fixed order: the task's text
  with its indented lines; each requirement the task cites, with its
  statement and the scenarios it cites (all of them when it cites the
  requirement alone), from the change's delta when the delta holds it,
  else from the living spec; each design decision it cites; the
  `contract.yaml` entry of each resource it names; the `precommit`
  steps whose scope covers the paths it names, with their fixes; the
  read-only paths it must not edit; and the task commit command. An
  id or a decision it cites that resolves nowhere is listed as
  unresolved. Nothing else of the change is printed.
- **The brief is deterministic and local** (`testing/FR-1288`). The
  same tree gives the same bytes, in text and in `--json`; an edit to
  text the task does not cite leaves its brief unchanged. That is what
  makes it testable and safe to paste into a prompt.
- **The lane protocol uses it.** `lagrange-lane-protocol` tells a lane
  to read the task brief before each task and to open a full artifact
  only for what the brief lists as unresolved or what the task says to
  read; the runner's task prompt can carry the same output.

## Overlap with other changes

- `testing/FR-1036` (`hand-back-a-lane-after-a-trial-merge`, built)
  and `verification/FR-047` stay: they answer "which contexts and rules
  does this change touch", per change and per context. This change adds
  the per-task view beside them and reuses their path-to-context map
  and gate planner.
- `tighten-ratchets-and-produce-derived-files` moves the gate and
  codemap tables into `mix gatehouse.brief --gates` and `--codemap`.
  No overlap; the task brief prints only the steps on the task's paths.
- `learn-agent-practices-from-run-metrics` keeps its practices block
  out of `--change`. This change does not print it either.
- `split-the-testing-capability` (approved) routes lane machinery to a
  new `gates` capability (its design D3). Both requirements here meet
  its rule and move there verbatim, ids kept, if it lands first.

## Non-Goals

- Choosing what a task cites. A task that cites nothing gets a brief
  with its text and gates only; citing is the planner's job, and
  `mix gatehouse.openspec.check` already checks ids resolve.
- Summarising or rewording any artifact. The brief prints sections as
  written.
- Printing the members a mechanism key implies
  (`derive-mechanism-members-in-contracts`). The brief names the
  mechanism table's path when one is set.
- A task format of its own. It reads the numbered checkbox lines both
  the `lagrange` schema and RESHER's `resher` schema write; a bare
  `FR-004` that more than one of the change's capabilities holds is
  listed as ambiguous, not guessed.

## Metric

- Bytes a lane reads before the first edit of a task (Read calls on the
  change's artifacts in lane transcripts): about 10 times the cited
  sections today, by the measure above; target under 2 times, counted
  over the first wave of lanes after the skill text lands.
- Brief bytes over change artifact bytes, per task: 7.7% and 9.9% on
  the two measured tasks; reported by the brief's tests on a fixture.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1287` (a task's brief prints only what
  the task cites and touches) and `testing/FR-1288` (the brief is
  deterministic and local).

## Impact

- `packages/gatehouse/lib/gatehouse/brief.ex`: the `--task` option in
  `main/3` and its usage line.
- A new `Gatehouse.Brief.Task` beside `Gatehouse.Brief.Change`.
- `packages/gatehouse/lib/mix/tasks/gatehouse.brief.ex`: the moduledoc.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`
  and its `evals/evals.json`.

## Consumers

- Lagrange: `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`
  tells every lane, in Lagrange and in products, to read
  `mix gatehouse.brief --change` today; it moves to `--task`.
- RESHER: its lanes run the same skill from the plugin; its open changes
  hold 29 tasks over 200,957 bytes in change 10 alone.

Cost: one module, one option, one skill paragraph and one eval.
Escape hatch: read the artifacts in full, as today; the brief writes
nothing and nothing requires it.
