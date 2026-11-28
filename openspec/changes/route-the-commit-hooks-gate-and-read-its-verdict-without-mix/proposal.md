## Why

Lane `lghookgate-1128` built `coding-loop/FR-1601` (the runner's gate judges the tree its task commit records) on `lane/lghookgate-1128` at 38145586b (pushed, landed as a hotfix by the orchestrator, not on main at this branch's base e54eca443). Its report (`~/lanes/lghookgate-1128.md`, "Risks, as draft texts" R1 and R3) leaves the commit hook's side open. Both are the pre-commit hook of `testing/FR-1344`, so they share one change.

- **R1, the hook's own gate runs where it is.** When no verdict stands for the staged tree, the hook runs `mix gatehouse.run precommit --tree` in the checkout (`lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:142`), with no route, while the runner's gate takes the route of `coding-loop/FR-723` (`lagrange@e54eca443:packages/gatehouse/lib/gatehouse/heavy_run/route.ex:35`). On the loop host that ran `registries` for 781 s in the hook of loop f1664faf task 1.2 (reported in the hookdrafts D1 draft).
- **R3, a green verdict still boots a Mix VM.** A passing commit runs the whole `mix gatehouse.run` to find the verdict, then reads the record again with `verdict-green.exs` (`lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:151`), a script that loads no Mix project (`lagrange@e54eca443:packages/gatehouse/priv/githooks/verdict-green.exs:5`). With FR-1601 the runner's commit tree is the gated tree, so a green row exists for nearly every runner commit and the VM boot is the hook's whole cost.

Reconciled with `reuse-the-runners-gate-for-the-tree-a-task-commits` (draft `testing/FR-1603`, on lane/hookdrafts-1128 at f154d5ac6, not on main): its part (1), the runner gates the tree it commits, is `coding-loop/FR-1601` of lghookgate-1128 (`lagrange@f154d5ac6:openspec/changes/reuse-the-runners-gate-for-the-tree-a-task-commits/specs/testing/spec.md:5`). Its part (2), reuse a green verdict, is on main as the FR-1113 rule inside `CommitGate.run/3`, except for its scenario S1 ("starts no `mix gatehouse.run`"), which is R3 here (`testing/FR-1610`). Its part (3), route the hook's gate, is R1 here (`testing/FR-1609`). Once this change is approved, FR-1603 has no part left that this change and FR-1601 do not carry; the recommendation to the approving person is to withdraw that draft rather than approve both.

Other open drafts checked: `skip-a-precommit-the-tree-already-passed` (`testing/FR-1113`) covers the reuse, not the VM; `answer-hook-refused-commits-by-rule-and-asks-by-loop-id` and `name-the-failed-steps-in-a-refused-commit-ask` (drafts) answer a refused commit, not where its gate runs.

## What Changes

- **`testing/FR-1609`: the hook's gate takes the route when no verdict stands.** With no green precommit verdict on the staged tree, the hook's `precommit --tree` asks the route of the runner's gate. A seat answer sends the tree to the seat and records the seat's verdict on the tree; only a `local` answer runs it in the checkout. `GATEHOUSE_LOCAL_ONLY=1` keeps it local.
- **`testing/FR-1610`: a green verdict on the staged tree passes with no Mix VM.** The hook first runs `verdict-green.exs` on the record and the staged tree; on exit 0 it prints `pre-commit  gate passed on tree T (recorded)` and exits 0 without starting `mix`. Otherwise it goes on as today (and as FR-1609).

## Non-Goals

- Which steps the gate runs, or a person's commit (it runs no step).
- The runner side (`coding-loop/FR-1601`, and `keep-the-gated-tree-when-a-step-rewrites-tracked-files`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1609` and `FR-1610`, beside `testing/FR-1344` and `testing/FR-1113`.

## Consumers

- `packages/gatehouse/priv/githooks/pre-commit`: every agent, runner and orchestrator commit in a repository with the hook installed.
  Cost: a routed hook gate waits for a seat like the runner's gate; a verdict read is one `elixir` script run.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` keeps the hook's gate local.
- `packages/gatehouse/lib/gatehouse/commit_gate.ex`: the hook's gate entry, which records the routed verdict on the staged tree.
  Cost: the seat's verdict must name the staged tree, as the lane gate's verdict line already does.
  Escape hatch: a seat that answers no verdict line leaves the hook to run the gate locally, as today.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runner commits whose hook boots a Mix VM with a green verdict on the tree | every one | 0 |
| Hook gates with no verdict that run on the loop host while the route answers a seat | every one (f1664faf 1.2, 781 s of `registries`) | 0 |

## Impact

- `packages/gatehouse/priv/githooks/pre-commit`, `packages/gatehouse/priv/githooks/verdict-green.exs`, `packages/gatehouse/lib/gatehouse/commit_gate.ex`, `packages/gatehouse/lib/gatehouse/heavy_run/route.ex` (read only).
