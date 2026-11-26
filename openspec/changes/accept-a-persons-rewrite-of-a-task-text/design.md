## Context

`TaskLedger.judge/5` reads each touched `tasks.md` at the base and in the
working tree; a task whose text differs is a finding unless an accepted SCR
covers it (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:100`).
For an agent the SCR counts only as the base holds it
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex:34`), and the
finding blocks (`Gatehouse.Actor.outcome/3`).

## Decisions

### D1. The commit is the proof, as for ceilings

Options: (a) let the SCR's acceptance count when any commit on the lane adds
it; (b) read the trailers of the commit that made the text change. Choice (b):
(a) would let an agent add an acceptance and rewrite in two commits (the case
`let-an-accepted-scr-rewrite-the-task-it-covers` D2 closes). A person commit is
one commit with the full person trailer set of D4 and `Change: <change>` that
touched that tasks.md; an agent commit lacks the person trailers.

### D2. The text must be the commit's text

The last commit touching the file is found with `git log --no-merges
--format=... BASE..HEAD -- PATH`; the task's text in the working tree must
equal its text at that commit. An agent that edits the same line after the
person's commit makes the last commit its own, so the person's trailers no
longer cover it and the finding returns. If the last commit is the person's but
the working tree differs from it (an uncommitted edit), the finding stays.

### D3. One parent, a named change

A merge commit is skipped, as `Gatehouse.Base.person_commit/3` skips it, and
the `Change:` trailer must name the change whose tasks.md changed, so one person
commit for change A sanctions nothing in change B.

### D4. The accepting commit carries the full person trailer set of FR-1302

The orchestrator decided to tighten, not loosen. The accepting commit must carry
every trailer that `verification/FR-1302` requires of a person commit:
`Approved-By: person`, `Approval-Rule: by-name` and a non-empty `Person:`, the
set `Gatehouse.Base.person_commit/3` reads, plus `Change:` naming the change
(D3). A commit with `Approved-By: person` and `Change:` only, as `6d949728e`
carried, is read as an agent edit and the finding stays; `Approved-By:
orchestrator`, a missing `Approval-Rule: by-name` or an empty `Person:` do the
same. The cost is that a person must commit a rewrite with the full set, and
`6d949728e` would not pass as it stands. The rule matches the one trailer proof
the gates already trust, so a half-written trailer is no weaker door for a plan
edit than for a ceiling raise.

## Risks

- Trailers are text; an agent that writes `Approved-By: person` itself passes.
  The same holds for every trailer rule today, and the hooks that keep an agent
  from committing as a person are the control, not this step.
- A person's commit that rewrites many tasks sanctions all of them at once,
  which is what a person's accept of one SCR does.

## Evidence

Read on 2026-11-26 from the log of lane `gapfix2-1125`
(`~/orch/gapfix2-work/step-task_ledger.log`, not in the tree):

    task_ledger: openspec/changes/fix-seven-loop-and-lane-gaps-found-on-1116/tasks.md:
      change fix-seven-loop-and-lane-gaps-found-on-1116 changed the text of task 2.2 since main:
      "2.2 Write `coding-loop/FR-513/S1` and `S2` first in ... Then apply design D2: ..." is now
      "2.2 Write ... Then, by SCR-002, keep a current muontrap build silent (done) and write
      the MCP entry of `Gatehouse.OpenSpec.SkillsInstall` as `sh -c ...`"
    task_ledger: blocked
      fix: edit the tasks.md above: put the task or its text back, or add the line its tick needs;
      a person commits a deliberate rewrite

- The commit is `6d949728e` (SCR-002 accept), trailers `Approved-By: person`.
  The branch inherits it from `lane/gapfix-1125`.
- `lagrange@61469e52a:packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex:43`
  reads the SCR at the base for an agent, so the lane's own acceptance commit
  did not sanction the rewrite.
- `lagrange@61469e52a:packages/gatehouse/lib/gatehouse/base.ex:423` already
  finds a person's commit for a path and is the model for the reader.
