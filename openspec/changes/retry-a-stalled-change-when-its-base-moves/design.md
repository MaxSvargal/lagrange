## Context

See proposal.md, Why. Today a stalled code loop ends in the runner's
`stall/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2329-2344`): it records a `verdict` event with
`task`, `verdict: "stalled"` and `reason`, keeps the branch (`keep/3`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2373-2377`), stores the reason as the task run's `ask` and ends the
loop `stalled`. The watch's `ran/2` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:725-789`) puts every change
with a non-orphaned loop into `ran`, `ended/3` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1245-1266`) maps
the newest `failed` or `stalled` loop to `{run, outcome, at}`, and
`decide/2` turns that into the final wait line (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:439-444`). The
loop resource records the base ref and the start commit (`base`, `commit`,
`packages/lagrange_loop/lib/lagrange/loop/store/loop.ex:59,68`).

The closest existing rule is `Lagrange.Loop.Refusals`
(`coding-loop/FR-312`): it keys a refused loop by change, kind, the tree
of `openspec/changes/<change>/` at the loop's commit and the shape of its
reasons, holds it while the tree is the same and a backoff runs, and
alerts once on a repeat (`packages/lagrange_loop/lib/lagrange/loop/refusals.ex:1-144`). The orphan rule resumes a
change from its newest branch (`resume_from/4`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1302-1310`) and
asks a person past its limit (`exhausted/4`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1315-1360`).

Evidence, observed on the dev1 watch on 2026-11-16 (orchestrator report,
not a timed measurement): 26 changes held as "ended stalled ... does not
start it again", many from 2026-11-14 on causes fixed since; about 80
more waiting on them through `depends_on`; 2 of 8 turn slots busy.

## Goals / Non-Goals

**Goals:** a stall caused by the base or the host clears itself on the next
base move; a stall that is the change's own is asked about once, with its
finding; every held change says what it waits for.

**Non-Goals:** reading the finding to guess whether the cause is gone;
changing what the runner calls a stall; retrying `failed`, `refused` or
`orphaned` loops (their own rules stand).

## Decisions

- **D1. The stall's base is the base commit the branch held when it
  stalled.** `stall/4` adds `base` (the merge base of the loop's branch
  and its base ref, read in the worktree) and `tree` (the tree id of the
  change's directory at that commit) to the stall verdict's `data`. A
  stall recorded before this change has neither, and reads the loop's
  `commit` and the tree there. *Alternative:* always the loop's start
  `commit`. Rejected: a loop that took the moving base in during its run
  (`continue-a-halted-task-while-its-tree-advances`) would read as moved
  when nothing changed after it stalled. *Alternative:* the time of the
  stall against the time of main's head. Rejected: time is not a base.

- **D2. Moved means contains-and-differs, or the change's own tree
  differs.** The base moved when the commit the watch reads differs from
  the stall's base and `git merge-base --is-ancestor STALL_BASE HEAD`
  holds. The second trigger, the change's directory tree differing, covers
  a base that was rewritten or reset (no longer containing the stall's
  base) and a watch that reads another ref than main. Both are one `git`
  call per stalled change per tick (26 changes: about 52 calls, each a few
  milliseconds); `Stalls` caches the answer by `{stall base, head}` for
  the tick. *Alternative:* require the move to touch files the stall
  names. Rejected: the stalls of 2026-11-14 were the host's and the
  gate's, outside the change's files, and the bounded count already caps
  the cost of a useless retry.

- **D3. A fixed cool-down, from the stall's time.** `stall_cooldown_minutes`
  (default 30) counts from the `at` `ended/3` already reads (the stalled
  loop's last event). It keeps a base that moves every few minutes from
  starting a retry while the host that caused the stall is still loaded.
  *Alternative:* the doubling backoff of `Refusals.backoff/1` or
  `coding-loop/FR-325`. Rejected: with two retries and a base-move gate, a
  doubling adds a parameter and no protection.

- **D4. A sibling of `Refusals`, not a branch inside `ran/2`.** A new
  `Lagrange.Loop.Stalls` reads the stall verdicts and the code loops of
  the repository once per tick and returns, by change, a head with `:loop`,
  `:task`, `:finding`, `:base`, `:count`, `:case` (`:moved`, `:cooling`,
  `:unmoved` or `:final`) and `:reason`, as `Refusals.held/3` does
  (`packages/lagrange_loop/lib/lagrange/loop/refusals.ex:42`). `ran/2` takes a change out of `ran` and into
  `resume` when its head's case is `:moved`; every other case keeps it in
  `ran` and its reason replaces the `ended` text. The decision itself is a
  pure function over the head, the head commit, the two git answers, `now`
  and the health settings, so the scenarios test it without a repository.
  *Alternative:* extend `Refusals` to cover stalls. Rejected: a refusal is
  a start that never ran, keyed by kind, with its own backoff and an
  orchestrator item; a stall is a run that ended, keyed by task, with a
  person item. Sharing the key shape is the reuse; sharing the module
  would tangle two rules.

- **D5. The retry goes through `decide/2` like any start.** A `:moved`
  change is an ordinary ready change: pause, claims, refusals, priority,
  stream cost, the follow-up backlog, room, exclusives and locks apply in
  their usual order (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:253-295`). The start event's `data` gets
  `retry_of` (the stalled loop's id) and `retry` (its number), which the
  next count reads. *Alternative:* a separate retry queue ahead of new
  starts. Rejected: a retry is not more urgent than the work behind it,
  and the admission rules already order the 26 changes by priority.

- **D6. The count is a run of identical stalls.** Walking a change's code
  loops newest first, refused and orphaned ones skipped, `Stalls` counts
  the loops that ended `stalled` on the newest stall's task with the same
  finding shape (`Spend.shape/1`, `packages/lagrange_loop/lib/lagrange/loop/spend.ex:59`, the shape asks fold by)
  and stops at the first other loop. A stall on another task or with
  another shape means the change progressed and starts a new count. The
  case is `:final` when the count exceeds `stall_retries`. A change that
  keeps stalling on new tasks is bounded by the spend hold of
  `coding-loop/FR-282` (`change_spend`), not by this count. *Alternative:*
  count every stall of the change. Rejected: a change that stalls once on
  each of five tasks moved each time, and a person would be asked about
  work that is advancing. *Alternative:* reset the count on each base move.
  Rejected: unbounded.

- **D7. The final ask is the orphan ask's shape.** `Stalls.alert/3` opens,
  through `Inbox.alert/3` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`, which runs `on_wait` once per
  key), an item of kind `stalled`, addressed to the person, keyed
  `stalled:CHANGE:LOOP` with LOOP the newest stalled loop, whose reason
  names the change, the task, "stalled C times, R of R retries used", the
  finding's first line and `mix lagrange.loop run CHANGE --from RUN`, and
  whose evidence is `mix lagrange.loop log RUN`; then it closes the other
  `stalled:` items (`Inbox.close/3`), as `exhausted/4` does for
  `orphaned:` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1359`). A change that left approved, or that a new
  loop runs, has no final head, so its item closes on the next tick.
  *Alternative:* address the orchestrator first. Rejected by the brief: a
  repeated stall after retries is a judgement on the change.

- **D8. The finding enters the first turn as a prompt section.** The
  watch passes `stalled: %{change => %{loop, task, finding, base, head}}`
  to the launch next to `resume:`; the runner hands it to the first
  `Prompt.first/1` (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:187`) of that task only, as a section
  "Earlier stall" after the task body: the loop's short id, the task, the
  finding text as recorded and "base moved from SHORT to SHORT". *Alternative:*
  write it into the change's handoff file. Rejected: the handoff belongs to
  the plan and is read by every turn; the finding is input to one turn.

- **D9. The wait lines come from the head.** `Stalls` builds the three
  texts of `coding-loop/FR-479`; `decide/2` uses them for the change's own
  line in place of `packages/lagrange_loop/lib/lagrange/loop/watch.ex:441-442`, and `blocker/4` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:776-778`)
  uses them for a dependant's blocker in place of "whose loop X ended
  stalled". `failed` loops keep the current text.

- **D10. The git reads move to `Git`.** `Refusals.tree/3`
  (`packages/lagrange_loop/lib/lagrange/loop/git.ex:178-185`) and `Git.ancestor?/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:174`) become
  public `Git.tree/3` and `Git.ancestor?/3`, used by both modules, with no
  behaviour change for refusals.

- **D11. Serialised behind the platform-crash restart.** Both changes edit
  `ran/2` and the `ended` map; `depends_on:
  [restart-a-loop-that-crashed-on-the-platform]` lets this one build on
  its class field instead of merging two rewrites of the same function.

- **D12. A retry is a new loop of the changes still open, never the old
  loop again.** The retry goes through `launch/7`, which creates a new
  `Loop` row whose `changes` are only the line `decide/2` picked from the
  base's approved, unarchived changes, and passes the stalled loop's
  branch as `from:`. It is the shape of `mix lagrange.loop run CHANGES
  --from STALLED --base main`. The watch never runs `run --loop ID` for a
  retry: the old loop's line still lists the changes archived since it
  stalled, and running it would run them again. Evidence: the hand
  restarts of the 26 loops stalled on dev1 on 2026-11-16.

- **D13. A retry runs in the watch's own unit shape.** With systemd, the
  retry starts through `unit/4` like any watch start: unit
  `lagrange-loop-<id8>` of the new loop, `RestartForceExitStatus=75`,
  the slice of `Limits.slice/0` (`lagrange-runs.slice`), and the loop
  unit's `EnvironmentFile` and passed environment. Only that shape counts
  as live for the watch's orphan and unit rules (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1107` `@unit`); a
  `lagrange-loop-op-*` unit a person starts by hand is not counted, so the
  retry must not use one.

- **D14. A change with a parked ask is never retried.** When a run of the
  change is `waiting` (`Inbox.waiting/1`), `Runner.hold_parked`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:520-547`) holds the change at the start of the new loop and the
  loop ends `waiting` at once. `Stalls.held/4` reads the waiting runs and
  gives such a change the case `:unmoved` with the reason "a run of it
  waits on an answer", whether or not the base moved, until the ask is
  answered or withdrawn.

### Enforcement

The rule is enforced in the watch's tick: `Stalls.held/4` feeds `ran/2`
and `decide/2`, so a stalled change can start only through the ordinary
start path. The scenarios of `coding-loop/FR-476` to `coding-loop/FR-479`
grade it; the config keys are checked at load by `Config.health!/1`
(`packages/lagrange_loop/lib/lagrange/loop/config.ex:299-312`).

## Reuse record

- `Lagrange.Loop.Refusals` (`packages/lagrange_loop/lib/lagrange/loop/refusals.ex`): adopted as the model (head per
  change, `held`/`alert` pair, tree key); not extended, see D4.
- `Lagrange.Loop.Watch.resume_from/4` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1302`): adopted for the
  branch to start from.
- `Lagrange.Loop.Watch.exhausted/4` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1315`): adopted as the shape
  of the person item and its closing.
- `Lagrange.Loop.Inbox.alert/3`, `Inbox.close/3` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:48,83`):
  adopted, the existing ask path.
- `Lagrange.Loop.Spend.shape/1` (`packages/lagrange_loop/lib/lagrange/loop/spend.ex:59`): adopted for "the same
  finding".
- `Lagrange.Loop.Git` `ancestor?/3`, `Refusals.tree/3`: adopted, made
  public (D10).
- `coding-loop/FR-325` backoff of `restart-a-loop-that-crashed-on-the-platform`:
  considered, not adopted (D3).
- `Lagrange.Loop.Health.stall/2` (the live-stall item of `coding-loop/FR-272`):
  considered; it watches a live loop that stopped moving, not an ended
  stalled loop, so it stays as it is.

## Risks / Trade-offs

- [The first deploy finds 26 stalled changes eligible at once] → they enter
  `decide/2` as ready changes, ordered by priority and capped by the
  machine's limit and the turn slots; no burst beyond what a normal day
  starts.
- [A retry spends tokens on a stall the base move did not fix] → at most
  `stall_retries` per task and finding, then a person item; the change's
  spend hold still applies.
- [A finding shape too loose folds two different causes] → it is the shape
  inbox asks already fold by; a false match only makes the ask come one
  retry earlier.
- [A stall recorded before this change has no `base`] → the loop's start
  commit stands in (D1); at worst such a change retries once more than
  needed.

## Migration Plan

No data migration: the new fields live in event `data`. Deploying the
watch makes held changes eligible on the next base move. Rollback:
`stall_retries: 0` makes every stall final (one person item each), or
reverting the watch restores today's silent wait.
