## Context

A lane's loop is: the gate fails, the lane fixes what the gate named, the gate
runs again. That loop converges on the instances the gate names and says
nothing about the class. On 2026-11-07 it cost rounds on the server: one
migration's unregistered `@contraction`, then two more; rules that landed on a
violating tree. The platform already keeps an incident journal and a ledger
(`learn-from-each-incident`) and makes a rule change run on the whole tree
(`verification/FR-1157`). What it lacks is the step between: the lane that
clears a class says so, finds every site, and leaves something that would fail
the next one.

Related changes, and what each leaves to this one:

- `learn-from-each-incident` (approved, `verification/FR-1013` to `FR-1018`):
  the journal, the signature, the ledger and `guarded`. D1 adds the class key
  over the signature; D2 to D4 add the lane-level record the ledger's
  `guarded` (a requirement id and a check, at archive) is too heavy for.
- `route-each-task-to-the-platforms-command` (`verification/FR-1157`): a rule
  change runs on the whole tree. A rule guard's sweep is that run.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) and
  `fit-every-package-under-its-complexity-ceiling` (`coding-loop/FR-208`):
  the hand-back and its refusals. D3 adds a step after the whole-tree checks,
  in the order of `FR-208/S5`: failed checks hide later steps.
- `report-every-failure-in-one-run` (`gates/FR-020`): the kept reports D3 reads.
- `report-cost-speed-and-quality-each-week` (`verification/FR-1133`): the
  weekly report D5 adds a section to.
- `run-every-gate-in-one-reference-environment`: the reference run produces
  the reports with the most failures at once.

### Measurements

None. The reported rounds are in the proposal. Task 6.1 reads the kept reports
and the first landed records and writes `MEASURED` rows in
`docs/agents/measurements.md`: classes cleared per week, the share with a
guard, and the rounds per class.

### Reuse record

| Need | Existing piece | What this change adds |
|---|---|---|
| A scrubbed failure line | the signature of `verification/FR-1013` (`Gatehouse.Lessons`) | `class_key/1` over it |
| Grouping and promotion | `mix lagrange.lessons` (`FR-1015`) | a second grouping by key and window |
| A failure per run and per worktree | `gates/FR-020`, the twenty kept reports | read for cleared classes |
| A throwaway merged tree and a verdict | `Gatehouse.Handback` (`testing/FR-1034`) | two steps in the verdict, `failure_record` and the guard proof |
| A rule over the whole tree | `Gatehouse.SourceRules.*`, `verification/FR-1157` | nothing |
| A regression guard's line | `# guards: <sha>, <defect>` (`docs/agents/testing-evidence.md`) | the class id as the defect |
| Fault-injection record | `Fault-injection:` and `Caught-by:` (`testing-evidence.md`) | used for an unproven guard |
| An SCR | `priv/openspec/templates/scr.md` | cited by `No-guard:` |
| The weekly report | `Gatehouse.OpenSpec.Metrics` (`verification/FR-1133`) | one section |

Candidates looked at and not taken: a new tracked file of classes (a second
ledger beside `openspec/lessons.tsv` and merge conflicts in a hot file); a
trailer-free record in `tasks.md` (a fix made outside a task has no line to
carry it, and a trailer travels with the commit through a squash that keeps
the body); `lessons:` in `contract.yaml` (`FR-1016`) for every fix (it needs a
requirement, which a small fix does not warrant).

## Decisions

### D1. The class is derived and never stored

`class_key/1` is a pure function on the signature string. It masks, in order:
backticked and quoted spans; tokens with a `/` or a file extension from the
list; dotted capitalized module names. The remaining words, and the step name
before the colon, are the key. Because it is derived, a change to the masks
re-groups the journal at the next read and changes no row, and a wrong mask is
fixed in one function. A class id is `binary_part(sha256(key), 0, 4)` in hex,
8 characters, short enough for a trailer and stable until the masks change.
When the masks change, a record written under the old id no longer matches;
the function keeps a table of retired masks so `class_id_for/2` accepts both
(the record check tries each mask set, newest first). Alternative: store a
class column; rejected, it changes the six-column shape of `FR-1013`.

### D2. The trailer is the record, because it travels with the commit

`Failure-class`, `Swept`, `Sites`, `Guard` and `No-guard` are git trailers read
by `git interpret-trailers --parse` over `BASE..HEAD`. A trailer is in the
commit that holds the fix, survives a rebase, is found by `git log`, and needs
no tracked file. `Gatehouse.FailureRecord.parse/1` reads the trailers of a
list of commit bodies into maps by class id; a class with its trailers in
several commits is merged; two `Guard` lines for one class join. `Sites:
3/3` is two integers because the check is arithmetic, and the prose of the
sweep is in `Swept:`, where a reviewer reads it. The loop's lane skill gets one
paragraph telling a lane the trailer shape.

### D3. Cleared classes come from the worktree's own kept reports

The reports of `gates/FR-020` are per worktree (they live in its `tmp/`), so a
class one lane sees fail is not another lane's. The hand-back lists the
reports with a timestamp after the lane's first commit, takes the union of the
class keys of their `fail` entries minus the newest report's, and for each
asks for a record. A `flake` or `environment` entry never counts. When the
newest report is from a run before the last commit, the hand-back's own
whole-tree run writes a fresh one (it is a gate run), so the comparison is
against the merged tree. A lane that never ran the gate has no report and so
needs no record; the hand-back's run is then its only report and clears
nothing, which is the honest answer: the platform saw no failure to clear.

### D4. A guard is the lane's, proven on the reverted fix

D3 gives the class; `Guard:` gives the check. The hand-back makes a copy of the
merged tree (it already makes one for the trial merge), restores the files the
lane's fix commits changed, except the guard's own files and test files, to
`BASE`, and runs the guard there with the class's file or message as the
oracle. A source rule runs through the `source_rules` step over the copy; a
gate step by its name; a test file by `mix test` in its package. The reverted
copy may not compile (the fix may add a module the guard needs); then the
guard is `unproven` and the existing fault-injection record is accepted in its
place, because that record is already the platform's proof that a test fails on
a fault. Alternative: always require the record and skip the re-run; rejected,
a record is a claim, and the re-run is the only thing that makes the claim
checkable at the moment of hand-back.

The ceiling-row refusal exists because `verification/FR-1157` lets a diff
excuse old hits with a ceiling row. For a new guard from a fix, that would
leave the sites the lane just said it fixed; so a `Guard:` rule with hits left,
or excused, is refused.

### D5. One section in the weekly report, and the recurrence read from the journal

`Gatehouse.OpenSpec.Metrics` already reads git history for the weekly report.
It scans the period's landed commits for `Failure-class` trailers, joins them
with `Guard`/`No-guard`, and compares each class key with the journal's rows
dated after the commit. A recurrence is a journal row with the same key after
the record: a guard that did not guard. The section prints ids, not paths, to
stay short; the verdict record keeps the detail.

## Enforcement mechanism

- The record: `mix gatehouse.handback` fails a lane that cleared a class
  without one (step `failure_record`), and the verdict is read by the lander.
- The guard: the proof of D4 is part of the same hand-back; a guard that cannot
  fail fails the lane.
- The rule over the tree: `verification/FR-1157` for a rule guard.
- The measure: `mix gatehouse.metrics` prints recurrence; a recurrence is
  visible to the owner weekly and promotes through `FR-1015`.
- Drift: one test builds a landed record, runs the metrics and runs the
  hand-back's parser on the same body, so the parser and the report cannot
  disagree about a trailer.

## Risks / Trade-offs

- A lane that clears a class by deleting the failing code needs a guard it
  cannot write; `No-guard:` with a reason is the way out, and the metrics print
  the reasons for the owner.
- The key masks can group two different problems (everything quoted is masked).
  The cost is a lane writing one record for two classes; the hand-back asks for
  each id it computed, and `Sites` can cover both. A mask that is too coarse
  shows as a class with many unlike sites in the report.
- Reverting files for the proof can fail for reasons that are not the guard's.
  The `unproven` path exists for this; its record is the weaker evidence, and
  the metrics count unproven guards so a rise is seen.
- A trailer can be written to satisfy the check and mean nothing. The
  arithmetic, the guard that exists and fails, and the reviewer reading
  `Swept:` are the three defenses; the check does not claim more.
