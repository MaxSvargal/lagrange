## Context

The lane push reads `Gatehouse.Verdicts.fetch(path, tree, "precommit")`
alone (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:71`).
A lane worktree cut from `~/lanes/lagrange-base` runs no pre-commit hook
that writes one, and the lane rules forbid a full precommit on the loop
host. So the only green a lane has is the check host's. A lane that ran the gate by `ssh` is served by `gates/FR-093` once `gates/FR-092` publishes; a lane that ran it through `Gatehouse.HeavyRun.Remote` needs the local row of `coding-loop/FR-968` when the mirror cannot be read.

## Decisions

- D1. Record at the source. The routed run already compares the seat's
  tree with the sent tree for prepush (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:267`); the same
  comparison for `precommit` is the cheapest proof that the green is of
  HEAD's tree. Alternative rejected: trust a pasted log line.
- D2. The seat ask and the publication of a seat's row are the approved
  `publish-gate-verdicts-on-the-mirror` (`gates/FR-092`, `gates/FR-093`):
  a lane that ran the gate by `ssh` is read through the mirror's notes.
  This change adds nothing there. Alternative rejected: a second path
  through `lagrange-lane-gate status --tree T`.
- D3. Only an `exit 0` of the same tree counts; a red, lost or other-tree
  end records nothing.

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

- A routed run that is lost or red records nothing and the push refuses, as today.
- The refusals of the Evidence came from lanes that ran the gate by `ssh`; `gates/FR-092` and `gates/FR-093` fix those. `coding-loop/FR-968` fixes the routed path only.
