## Context

`Lagrange.Loop.Watch.tick/2` reads the base into a detached view, decides
what starts (`decide/2`) and launches each loop as a `Loop` row with
`commit` set to the base commit it read (`launch/7`). The loop's runner
(`Runner.run/3`, and `PlanRun.run/3` through it) runs the preflight first;
a preflight reason ends the loop `refused` with a `refused_start` event
(`Runner.refuse/5`, `runner.ex:156`).

What holds a refused change today:

- Code loops: `Watch.ran/3` splits refused loops out and holds a change
  only when a refused loop's commit equals the commit just read
  (`watch.ex:527`). The next base move releases it.
- Plan runs: `ran/3` reads only `kind == "code"` (`watch.ex:523`), so
  refused plan runs fall to `unlanded/2` (`coding-loop/FR-281`), which
  holds a plan run that ended without landing, whatever the outcome
  (`watch.ex:678`), until `openspec/changes/<change>/` differs between
  the run's commit and the base (`watch.ex:685`). A refusal caused by the
  host is never retried.

The preflight validates with `openspec validate CHANGE --strict` run in
the repository root's working tree (`preflight.ex:76`, `cd: root`), not
in the commit the watch read.

### The 2026-11-12 evidence (dev server, read-only)

| Change | Kind | Refused starts | Distinct base commits | Window (UTC) |
|---|---|---|---|---|
| `close-four-landing-holes` | plan | 105 | 20 | 09:20 to 13:36 |
| `tolerate-an-unreachable-apt-source` | code | 20 | 20 | 09:55 to 13:26 |
| `say-why-the-loop-stalls` | code | 9 | 9 | 09:26 to 13:26 |
| `follow-the-loop-base-upstream` | code | 12 | 12 | 09:22 to 11:35 |

Each reason was "fails openspec validate --strict: Unknown item". The
server checkout was a detached HEAD at `350d4f77f` (2026-11-11 18:54,
reflog), older than the changes; the change tree was the same at every
commit (`33513e524` for `close-four-landing-holes` at `139a3ae53` and
`db1f0b266`). The checkout moved to `eebbcd6da` at 13:38:09 UTC, and the
next start of each change converged (13:37 to 14:08). The running watch
then ran `350d4f77f`'s code, which has no `coding-loop/FR-281`: that is
why the plan run repeated about five times per commit. Code loops
repeated once per commit, the gap that `main` still has.

The duplicate asks: 52 plan runs of `budget-each-loops-machine-share`,
`route-turns-by-measured-results`, `add-a-person-to-the-host` and
`send-each-person-a-daily-digest`, each its own `Loop` row, one opus
coder turn halted with `peak` 223884 over `budget` 220000 and no tool
call, then an `overflow` ask. Six of the runs of one change share base
commit `d8d5a736`. `coding-loop/FR-279` now parks that turn `blocked` and
`coding-loop/FR-280` stops planning a change whose plan run waits; both
are on `main`. The 52 runs still wait, `coding-loop/FR-286` holds each
change and asks to "answer one".

`metrics` for RESHER: `~/loops/resher` has 13 `refused_start`, 3
`crashed` and 2 `orphaned` events in the week, all `orphaned` without a
unit, and `health_metrics/3` reads none of the first two kinds
(`status.ex:75`).

## Decisions

### D1. A refusal key over the change tree, not the commit

`Lagrange.Loop.Refusals.key/3` is `{change, kind, tree, shape}`: the tree
is `git rev-parse <loop.commit>:openspec/changes/<change>` in the root,
the shape is `Spend`'s ask shape (made public as `Spend.shape/1`) over the
joined reasons. `Refusals.held/3` reads the refused `Loop` rows of the
repository with their `refused_start` events, newest first per change
and kind, counts the identical run at the head, and answers
`{:held, until, count, loop}` or `:free` for the commit the watch reads:
free when the newest loop of that change and kind is not refused, when
the tree at the read commit differs from the key's, or when
`now >= at + backoff(count)`.

`backoff(n) = min(15 min * 2^(n-1), 4 h)`. Why these: the watch ticks
every 60 to 90 s, so 15 minutes cuts a fixed refusal from about 10 starts
to one, and 4 hours still retries a host fault several times a day
without a person.

Rejected: keying by the base commit (today's rule; a busy base moves every
few minutes). Rejected: holding until the change text changes
(`coding-loop/FR-281`'s rule; a host fault never clears it).

### D2. One place in the tick

`ran/3` stops adding refused code loops at the same commit to `held`;
`unlanded/2` skips plan loops whose outcome is `refused`. Both kinds go
through `Refusals.held/3` once per tick, and `decide/2` takes the result
as `ctx.refused` (reason by change and kind), checked after `paused` and
before the claim, like the other holds. Plan rows filtered by `plan?/2`
drop a held change and add its waiting reason.

### D3. One inbox item per change and kind

`Refusals.alert/3` calls `Inbox.alert/3` with key
`refused:<change>:<kind>`, addressee `orchestrator`, from the second
identical refusal; the item's reason is rewritten in place on each
further one. `Inbox.close(root, "refused:", keep)` runs each tick with
the keys still held, so a start that passes the preflight closes it.

### D4. Ask groups in `Inbox.entries/2` and the answer

`entries/2` groups waiting runs by `{change, task, Spend.shape(ask)}`;
a group of one is listed as today. `Runner.answer/4`, after it resumes
the answered run, calls `Inbox.withdraw_group/3`, which ends the other
runs of the group with `Inbox.withdraw/2`'s existing write (`:fault`
action, `skipped` event), reason `answered through <id>`.

### D5. Two counters in `health_metrics/3`

The event filter adds `refused_start` and `crashed`; `day/8` takes the
two counts and `unattended` requires both 0. The `metrics` line appends
`refused N  crashed N` before `unattended`.

### D6. The preflight validates an extract of the start commit

`Preflight.validate/2` runs `git archive <start commit> openspec` from the
root into a fresh directory under `System.tmp_dir!/0`, runs `openspec
validate CHANGE --strict` there, and removes the directory in an
`after`. The start commit is `start.base`, which `Runner.run/3` already
sets to its start point. Only `openspec/` is extracted: the validation
reads nothing else. Rejected: a detached worktree of the start commit
(a `git worktree add` per start, and a worktree to prune when the run
dies); the watch's view (a run started by hand has none, and the view may
read another commit than the run starts from).

### D7. A plan run keeps its start status

`plan?/2` (`watch.ex:304`) adds three skips before its approval check:
a status past `approved`, a ticked task in `tasks.md`, and an approved
change that holds `tasks.md`. `Roadmap.planned?/3` (`roadmap.ex:313`)
stays as it is for the roadmap; the watch stops reading it as "needs a
plan". `PlanRun.draft/4` (`plan_run.ex:360`) is removed: a reviewer
block keeps branch `plan/<change>/<run>` unlanded and opens one question
through `Inbox.alert/3` naming it, and a landed plan's `.openspec.yaml`
status is reset to the start commit's value with a `status_kept` event
when the planner turn changed it. This replaces the draft landing of
`coding-loop/FR-027` for approved changes only; a draft change planned
on request still lands as `draft`. Rejected: a status check in
`Land.land/3` (it cannot tell a plan's status write from a person's).

### D8. The landing is the only base writer, and divergence is visible

`PlanRun.land/4` already merges through `Land.land/3` from the run's
worktree; `coding-loop/FR-317` pins that the base gets exactly that
merge and nothing on a red gate. `Git.fetch_base/2` returns
`{:diverged, local, remote, ahead, behind, subjects}` where
`Git.follow/2` (`git.ex:103`) prints "kept local" today; the tick keeps
one `Inbox` item keyed `diverged:<branch>` through `Inbox.alert/3` and
closes it with `Inbox.close/3` once `fetch_base` returns anything else.
`Status` prints the open item as one `diverged` line. The loop never
resets the local base itself: the 68 local commits on the dev server
may hold work, and the orchestrator decides.

### D9. Pin first, settings second

Before `Git.fast_forward/4` (`git.ex:109`) moves the checkout, the tick
reads `mix.lock` at the fetched commit with `git show <commit>:mix.lock`
and compares its `lagrange` git ref with the running pin, which the
release reads from its own `mix.lock` once at start (a `:pin` seam in
tests). A different pin skips `Config.load/1` (`watch.ex:61`) and every
start, keeps one `pin:<branch>` item, fast-forwards, runs `mix
deps.get` in the checkout (a `:deps_get` seam), and exits 75. The unit
and its restart are those of `coding-loop/FR-310` in
`restart-the-watch-on-new-code`; this change only adds the pin as a
second cause for that exit and does not restate its unit rules. If that
change lands later, the exit 75 here still restarts the unit through
`Restart=on-failure`. `Config.load/1` is wrapped so an `ArgumentError`
from `Keyword.validate!/2` (`config.ex:111` of the old pin) becomes one
waiting reason and the same item. Rejected: reading `.gatehouse.exs`
from the running pin's commit (the product owns its settings; an old
file would hide a new key the person meant to apply).

## Reuse record

- The ask shape of `coding-loop/FR-286` (`Spend.shape/1`), for both the
  refusal key and the ask groups.
- `Inbox.alert/3` and `Inbox.close/3` for the refusal item, as
  `exhausted/4` does for orphaned changes.
- `Inbox.withdraw/2`'s write for the answered group, by
  `coding-loop/FR-248`.
- `Loop.outcome == :refused` and the `refused_start` event the runner
  already records; no new store table or column.

## Enforcement

- `coding-loop/FR-312/S1` to `S5` in a new
  `packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs`
  over the fixture repository and `:start` seam of `watch_unit_test.exs`,
  with refused loops written through `Runner`'s preflight seam
  (`preflight: [validate: fn ...]`) and the clock through `:now`.
- `coding-loop/FR-313/S1` to `S3` in a new
  `packages/lagrange_loop/test/lagrange/loop/inbox_same_ask_test.exs`
  with waiting `TaskRun` rows and the recorded agent turns of the answer
  tests.
- `coding-loop/FR-314/S1` and `S2` in the existing
  `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`.
- `coding-loop/FR-315/S1` and `S2` in the existing
  `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs` with the
  real `openspec` CLI over a checkout detached on an older commit.

- `coding-loop/FR-316/S1` to `S3` and `coding-loop/FR-317/S1` and `S2`
  in a new `packages/lagrange_loop/test/lagrange/loop/plan_status_test.exs`
  over the fixture repository and scripted reviewer of
  `plan_approval_test.exs`.
- `coding-loop/FR-318/S1` and `S2` in the existing
  `packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs`.
- `coding-loop/FR-319/S1` to `S3` in a new
  `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs` with
  `:pin` and `:deps_get` seams.

## Risks

- A refusal whose reason carries free text that changes every run (a
  timestamp in words) never reads identical and keeps today's rate; the
  shape strips digits, which covers the reasons the runner writes today.

- An approved change whose `tasks.md` is wrong is no longer replanned
  by the watch; a person reopens it as `draft` or runs `mix
  lagrange.loop plan CHANGE`.
- A pin change on every base move (a Lagrange bump per commit) restarts
  the watch each time; one restart per bump is the intended cost.

## Open Questions

None.
