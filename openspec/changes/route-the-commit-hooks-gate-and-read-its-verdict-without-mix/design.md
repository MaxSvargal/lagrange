## Context

Risk texts R1 and R3 of lane lghookgate-1128 (`~/lanes/lghookgate-1128.md`, "Risks, as draft texts"), reconciled with parts (2) and (3) of the hookdrafts D1 draft `reuse-the-runners-gate-for-the-tree-a-task-commits` (lane/hookdrafts-1128 f154d5ac6), as the lghookgate report recommends ("How this relates to D1 on lane/hookdrafts-1128").

## Decisions

- D1: the verdict read comes first in the hook and is the existing `verdict-green.exs`, so the hook and the after-gate check read one rule; the row must be a `precommit` row on the staged tree with status `ok`.
- D2: the routed hook gate reuses the route's decision of the runner's gate (`Gatehouse.HeavyRun.Route.decide/4`) and the bundle send of `coding-loop/FR-764`; the hook never sends a bundle itself.
- D3: a seat's refusal (exit 75) or a lost seat runs the gate locally once, as the runner's route falls back; the hook's exit rules of `testing/FR-1217` stay.

## Evidence

- Code read on origin/main: `lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:142` (the gate in the checkout), `lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:151` (the record read after the VM), `lagrange@e54eca443:packages/gatehouse/priv/githooks/verdict-green.exs:5` (loads no Mix project), `lagrange@e54eca443:packages/gatehouse/lib/gatehouse/heavy_run/route.ex:35` (the route's decision).
- Read on lane/hookdrafts-1128: `lagrange@f154d5ac6:openspec/changes/reuse-the-runners-gate-for-the-tree-a-task-commits/specs/testing/spec.md:5` (FR-1603's three parts) and its S1 (no `mix gatehouse.run` on a green verdict).
- REPORTED in that draft (measured by hookdrafts-1128 on 130, not re-measured): the hook of loop f1664faf task 1.2 ran `registries` for 781 s on the loop host after the runner's routed gate had passed on another tree.
