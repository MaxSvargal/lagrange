## Context

`run-a-change-through-a-coding-loop` leaves a converged change on its
branch. Since 2026-11-05 no person reads the code
(`keep-people-on-the-specs-and-agents-on-the-code`): another agent judges
the change against what was approved, and the runner archives it and
moves the base. A plan lands the same way
(`start-a-loop-when-a-change-is-approved`). The owner's simplification
review (2026-11-05) left the loop two agent roles, a coder that writes
and a reviewer that cannot, and made the reviewer decide change requests
too, so no separate judge role or draft exists. The owner's decision of
2026-11-05 added a review of the result in three places with one record,
by agents and people, after landing for most changes and before it for
`critical` ones.

## Decisions

- **A change the loop runs is never `in-progress` on the base.** Ticks and
  commits land on the run's branch; the base sees the change go from
  approved to archived in one merge commit. What is running now is the
  loop's `status`, not a field a person or agent edits.
- **The reviewer is one role with three inputs.** It is a fresh session
  per verdict, on the `reviewer:` model of the change's radius (by
  default the fallback model, `coding-loop/FR-022`), with `--tools "Read,Grep,Glob"`
  (`cli/args.ex:197-210`) and a final JSON verdict validated against a
  schema (`--json-schema`, `structured_output`, `cli/args.ex:306`). It
  judges a finished diff (`coding-loop/FR-019`), a change request
  (`coding-loop/FR-035`) and, under `plan_approval: :auto`, a plan
  (`coding-loop/FR-027` in `start-a-loop-when-a-change-is-approved`). It gets the specification and the diff, never the
  coder's reasoning. One model judging its own output prefers it
  (Panickssery et al., arXiv 2404.13076), and judges of code are
  unreliable when they share the author's blind spots (CodeJudgeBench,
  arXiv 2507.10535), so the reviewer always runs on the other model, for
  every change, and the start refuses one model for both roles at any
  radius (`coding-loop/FR-019/S3`). The earlier draft asked for that only
  for `critical`; the fallback model is already pinned for the restart,
  so the rule costs a product nothing. A model per radius
  (`coding-loop/FR-022`) lets a product put its strongest reviewer on
  `critical` and a cheaper one on `contained` without giving up the
  other-model rule at either.
- **For a change request, the other model is the one that did not write
  it.** A request the restart filed was written on the fallback model, so
  its reviewer runs on the coder's model (`coding-loop/FR-035/S5`).
  Independence holds by construction otherwise: the reviewer never
  writes, so it never judges its own request.
- **Deterministic checks first, and a verdict never overrides a red
  check.** The radius's `finish:` commands run before the reviewer, so no
  reviewer session is paid for a change a command rejects; a request's
  checks (text found once, validate, ids, no scenario removed without a
  replacement) reject it before a session starts. The reviewer is told to
  skip style: the gates own it.
- **`unknown` is a verdict.** A reviewer that cannot decide says so; one
  more fresh session, then the orchestrator, which may escalate. A forced `pass` or `block` is a
  guess the loop would act on.
- **The reviewer decides a change request within limits.** A person is the
  last step of the ladder (repairs, one restart, a request, the
  reviewer), not the first. An accepted request is applied as text: the
  template's current text is replaced by its proposed replacement in the
  named file, in one runner commit with `Reviewed-by:`, so what was
  judged is exactly what lands. Exceptions leave the reviewer, each
  decidable from the files or the verdict, and the owner's role decision
  of 2026-11-05 splits them by addressee (`coding-loop/FR-054`). To the
  person, as the escalation list says: a file outside the change, a
  requirement already archived under `openspec/specs/`, the principles
  or the `openspec:` settings; a `critical` change; the reviewer marking
  tenant isolation, money, security, lost data or a contradiction
  between specifications. To the orchestrator first: two non-accepting
  verdicts or a second `unknown`, and every request while a breaker
  holds. Those are disagreements about how to meet a specification the
  person already approved, which the orchestrator can settle by reading
  the evidence, by a `plan --note`, or by escalating. The owner
  asked for "an archived requirement of another capability"; which
  capability a requirement serves is not decidable from a request, so any
  archived requirement goes to a person, the stricter reading.
- **An accepted request is followed by mutants.** The owner asked that it
  keep or raise the mutation score of touched modules. No per-module
  score of the base is stored, so the decidable form is used: the finish
  runs `mix gatehouse.mutate` on the change's diff and a mutant surviving
  on a changed line goes to a repair.
- **Breakers take requests from the reviewer.** More than `scr_daily`
  accepted requests in a day, or 2 of the last 10 reverted by a person,
  hold the reviewer's request decisions until `resume --scr`. While it
  holds, requests go to the orchestrator first and their escalation
  items to the person; the held breaker is itself a person's item, since
  it says the reviewer's judgment is in doubt, and only the person lifts
  it (`resume --scr` refuses `--by orchestrator`). `scr revert` refuses
  an agent actor (`verification/FR-1003`). Alternative: send every
  request to the person while the breaker holds (the earlier draft;
  rejected by the owner's role split: the breaker distrusts the
  reviewer, not the orchestrator).
- **The finish is the runner's, through the same gate.** Archive and lock
  are one commit; the rebase is graded again before the base moves, so a
  base that moved under the run never turns red. Push stays off unless the
  product turns it on, because publishing is outward-facing.
- **Archive is a runner step, not the reviewer's or a skill's.** Archiving
  is mechanical: `openspec archive` and the lock either pass or refuse. The
  reviewer stays read-only so it can only judge, and a skill would spend a
  session on a command. An agent is called only when the command refuses,
  as a repair run holding its error.
- **Landing is a compare-and-swap, not a lock.** `git update-ref
  refs/heads/BASE NEW OLD` moves the base only if it still points at the
  head the branch was rebased on and graded over; a failed swap means
  another landing won, so the branch is rebased and graded again. No lock
  file can be left behind by a crash, and no queue order is kept: each
  failed swap is another change landing, so the loop as a whole always
  progresses. When a checkout has the base checked out, `update-ref`
  would move the ref under its files and leave an inverted diff in its
  `git status`, so the swap is `git merge --ff-only NEW` in that checkout,
  which refuses on the same condition and moves the files with the ref.
  A person's uncommitted change that blocks it parks the landing with the
  files named, rather than touching their work.
- **One merge commit per change.** The swap moves the base to a
  `--no-ff` merge M of the rebased branch, not to the branch tip. M's
  tree is the graded tree, so the CAS still lands exactly what the gate
  saw; the base's first-parent history reads one commit per change, and
  `git revert -m 1 M` undoes a whole change in one commit. The rebase
  stays: it is what the gate grades, and it keeps each branch's commits
  in order on top of the base. Alternative: squash (rejected: it loses
  the per-task commits the run events and closing notes name).
- **One review record, three doors** (`coding-loop/FR-043`). The owner
  asked that a person review from the chat that approved the work, from
  the loop's MCP tools, or from git. The record is a row in the loop's
  database, so concurrent calls are decided one at a time as answers are
  (`coding-loop/FR-014`); the chat and the command line are the same
  subcommands (`coding-loop/FR-009`), so they cannot disagree; and the
  runner mirrors the row to a git note on M under
  `refs/notes/loop-review`, so a person in `git log --notes=loop-review`
  sees the verdict and every decision beside the commit. A note, not a
  file in the archive: the archive lands in M, so a file there could not
  hold decisions made after M without another commit on the base.
  Reviewers are agents and people; an agent and the orchestrator may
  comment, and only a person accepts or rejects (`coding-loop/FR-043/S5`),
  the owner's role split: the person accepts or rejects results.
- **Review after landing, except for `critical`.** A `contained` or
  `coupled` change has passed the gates, the radius's finish and the
  reviewer on the other model; holding it for a person would stall every
  dependent change for the cost of a read that rarely changes the
  outcome. A `critical` change touches what the product rule calls harm
  (money, tenant isolation, lost data, security), so it waits for a
  person's accept before its swap. Waiting before the swap, not before
  the merge, means a base that moved while it waited is rebased and
  graded again at landing as any other.
- **A rejection reverts, unless something already builds on it**
  (`coding-loop/FR-044`). A revert of M is one runner commit, graded and
  landed as any change. When a landed change depends on the rejected
  one, or the revert does not apply cleanly or turns the base red, a
  revert would break more than it fixes, so the runner starts a fix run
  holding the person's reason as a finding instead. The red-base revert
  of `revert-a-red-base-and-stop-on-cost` is a different trigger and
  stays there.
- **The runner cleans up what it made.** It removes the worktree and branch
  when the change lands, and `gc` finds what a crash left. It reads its own
  run table, not branch names, so a person's branch is never removed.
- **Landing is one requirement, the finish one caller.** Rebase, finish
  gate, swap and the recorded head are `coding-loop/FR-032`, so a plan
  lands as a finish does without a copy of the steps.
- **A recorded head is a green base, in the one verdict record.** The
  finish gate passed on that tree when it landed, so the check before
  the first turn (`coding-loop/FR-021`) reads the verdict instead of
  grading the head again; a head with no verdict is graded in a scratch
  worktree. The verdict goes to the record `hand-back-a-lane-after-a-trial-merge`
  introduces for trial merges (`testing/FR-1034`), keyed by
  `Gates.tree_hash/1`: a lane's trial merge, a loop's landing and a
  staging deploy's stability check all ask "did the gate pass on this
  tree", so one record answers all three and the loop keeps none of its
  own (rework check, 2026-11-05). The `prepush` ledger cannot serve,
  since it is per checkout and is deleted after a fully green run
  (`gates.ex:409-410`).
- **A critical change needs mutants.** Without a mutation command in
  `finish: [critical:]` the last oracle of a change no person reads is
  missing, so the start refuses before a turn is paid.

## Metrics and removal rules

The reviewer encodes one assumption: a read-only second model finds what
the gates miss. `status` tests it over the last 20 reviewed changes
(`coding-loop/FR-019/S5`): a blocking finding counts as acted on when the
repair run that held it changed the file it names. Under 10% acted on,
`status` names "reviewer rarely acted on", and a person may make the
reviewer advisory (its findings logged, not blocking). Change-request
figures are `status`'s accepted, rejected, escalated and reverted counts
(`coding-loop/FR-036`); a revert share near the breaker means the
reviewer accepts what people undo. Every rule is checked again on a model
upgrade.

## Reuse record

- `Gates.tree_hash/1` and `Gatehouse.HeavyRun` (held by `prepush`).
- The verdict record keyed by tree hash
  (`hand-back-a-lane-after-a-trial-merge`, `testing/FR-1034`).
- `git update-ref` with an old value, `git merge --no-ff` and
  `--ff-only`, `git revert -m 1`, and `git notes`.
- The follow-up writer (`coding-loop/FR-041`) for comments, and the
  repair run for a rejection with dependents.
- `openspec archive` and `mix gatehouse.openspec.lock --write`.
- `--tools` and `--json-schema` in `lagrange_model_access`.
- `GATEHOUSE_ACTOR` values from `verification/FR-1003`.
- The SCR template's current text and proposed replacement.
- The core's repair run and asks for findings, conflicts and refusals.

## Risks / Trade-offs

- **No person has to read the code.** The trade is stated in
  `keep-people-on-the-specs-and-agents-on-the-code`; the reviewer on
  another model and the radius's finish commands are its compensation,
  and a person may review any result and must accept a `critical` one.
- **A rejected change was already used.** Between landing and a
  rejection, other loops start from a base that holds it. The revert is
  graded like any change, and a dependent turns the rejection into a fix
  run instead.
- **An agent changes a draft's specification.** Bounded by the checks,
  the exceptions, the breakers and `scr revert`; every accepted request
  is one commit a person can read and revert.
- **Landings regrade after a lost swap.** Two finishes at once cost one
  extra finish gate; a rerun after a failure skips the steps the `prepush`
  ledger holds as passed on the same tree.

## Enforcement

The reviewer's tools cannot write (`coding-loop/FR-019/S2`). The finish
commit and an applied request are made with `GATEHOUSE_ACTOR=runner`. The
base moves only by the swap (`coding-loop/FR-032/S1`). `gc` reads the run
table, not branch names (`coding-loop/FR-026/S3`). `scr revert` refuses
an agent (`coding-loop/FR-036/S3`), as do `accept` and `reject`
(`coding-loop/FR-043/S3`).

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `review-each-diff` (`verification/FR-906`, `verification/FR-910`)
  builds one report per diff (blast radius, surviving mutants, affected
  tests, scope) and the plug-in for an outside model judge; that change
  owns the report and the judge, so the reviewer's prompt holds that
  report beside the diff, and this change owns only the verdict, the
  repair rounds and the change-request decision.

## Open Questions

None.
