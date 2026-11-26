## Context

The lane push reads `Gatehouse.Verdicts.fetch(path, tree, "precommit")`
alone (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:71`).
A lane worktree cut from `~/lanes/lagrange-base` runs no pre-commit hook
that writes one, and the lane rules forbid a full precommit on the loop
host. So the only green a lane has is the check host's.

## Decisions

- D1. Record at the source. The routed run already compares the seat's
  tree with the sent tree for prepush (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:267`); the same
  comparison for `precommit` is the cheapest proof that the green is of
  HEAD's tree. Alternative rejected: trust a pasted log line.
- D2. Ask the seat as a fallback, for lanes that ran the gate by `ssh`
  directly. The seat's `status ID` line carries the tree and the exit
  (`lagrange-lane-gate:57`); a `--tree T` form finds the run by its tree. Alternative rejected: write verdict rows on
  178 and copy them to 130. That is the shared verdict store of
  archdrafts-1126.
- D3. A seat answer that is lost, running or red refuses. Only an
  `exit 0` of the same tree counts.

## Evidence

- `~/lanes/seathealth-1126.md` (2026-11-26), Push: "`mix gatehouse.lane.push`
  refused: no precommit verdict is recorded for HEAD's tree; nothing
  pushed (lagrange-base runs no pre-commit hook)". The 178 gate was green,
  and the lane was pushed with `git push origin lane/seathealth-1126`
  (4f2da5731).
- `~/lanes/seathealth-1126.md` line 32 and `~/lanes/msgcheck-1126.md` line 24:
  msgcheck-1126 tree 1cffb3d7 was green on 178 seat 3, and `lane.push`
  refused with the same text. It reads only local verdicts, a 178 green
  writes none to dev1, and the lane stayed unpushed.
- `~/lanes/wavedraft-1126.md`: the same refusal on a draft-only lane whose
  hooks path held message hooks only.
- `lagrange-lane-gate` has no `lagrange-verdict` call: a grep for
  `verdict` in the script finds none.

## Risks

- A seat whose log was pruned answers no run: the push refuses, as today.
