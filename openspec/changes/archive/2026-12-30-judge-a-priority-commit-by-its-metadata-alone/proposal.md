## Why

`mix lagrange.loop priority CHANGE N` writes one `priority:` line in the
change's `.openspec.yaml` and commits it in the loop's checkout "through the
product's commit hooks"
(`packages/lagrange_loop/lib/lagrange/loop/priority.ex:5-8`,
`packages/lagrange_loop/lib/lagrange/loop/priority.ex:43`,
`coding-loop/FR-055`). In a loop checkout the hooks are Gatehouse's
(`core.hookspath deps/lagrange/packages/gatehouse/priv/githooks` in the RESHER
loop's `.git/config`). For an orchestrator, agent or runner the `pre-commit`
hook runs the whole precommit gate on the staged tree
(`packages/gatehouse/priv/githooks/pre-commit:129-142`, `testing/FR-1344`),
and `Gatehouse.CommitGate` runs every step of the product's precommit when no
verdict stands on that tree
(`packages/gatehouse/lib/gatehouse/commit_gate.ex:25-45`,
`packages/gatehouse/lib/gatehouse/commit_gate.ex:132`). A priority commit
always makes a new tree, so no verdict ever stands on it.

For RESHER that is its whole `mix precommit`, the test suite included. On
2026-11-23 the RESHER loop's commit gate ran 8060.9 s and ended red on ExUnit
180000 ms timeouts under load, refusing the commit; the orchestrator reports
it as a `priority` commit. A priority change touches only loop state: the
watch reads `priority:` to order starts (`coding-loop/FR-016`) and no product
code, test or build reads it. FR-055 asks that the commit "pass the metadata
checks" the hooks run; it never needed the product's tests.

## What Changes

- **`coding-loop/FR-791`: a loop-state commit is judged by its metadata
  alone.** When the actor is `orchestrator` and the staged tree differs from
  HEAD's tree only in `openspec/changes/*/.openspec.yaml` files of open
  changes, and in those only in the loop-state keys `priority`, `hold` and
  `hold_by`, the commit gate runs no step of the product's precommit. It
  checks that each such file still parses through the dialect with every
  other key unchanged, records a green verdict on the tree with the reason
  `loop state only: priority of CHANGE`, and the commit goes on. Any other
  difference, or any other actor, runs the whole gate as today.

## Non-Goals

- Skipping the hook. The hook runs; the gate decides what the tree needs.
- How the command reaches the loop: approved
  `cut-the-orchestrators-load-found-on-1122` (`coding-loop/FR-757`, branch
  `person/approve-lessons-1122`) serves `priority` from the watch, which
  removes the build-lock wait but still makes the same commit.
- The `hold` and `unhold` commands of the draft
  `hold-a-change-from-its-spec-file`: their commits change the same keys and
  take the same path once that change lands; this change adds no command.
- An agent's or runner's commit, which the full gate keeps judging.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-791` (added). It narrows which steps
  `testing/FR-1344` runs for a loop-state tree and keeps `coding-loop/FR-055`'s
  rule that the commit goes through the hooks.

## Impact

- `packages/gatehouse/lib/gatehouse/commit_gate.ex`: the loop-state path
  before `Gates.main/3`.
- A small `Gatehouse.LoopState` module that compares two trees' metadata.
- `packages/gatehouse/test/gatehouse/commit_gate_loop_state_test.exs` and
  `packages/lagrange_loop/test/lagrange/loop/priority_commit_gate_test.exs`
  (new).

## Consumers

- RESHER and Lagrange loops on `dev1`. Cost: none. Escape hatch:
  `gates: [loop_state_commits: :full]` in `.gatehouse.exs` runs the whole
  gate again.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Wall time of a priority commit in the RESHER loop | 8060.9 s, red (MEASURED 2026-11-23) | under 30 s |
| Product test runs per priority commit | 1 full suite | 0 |
