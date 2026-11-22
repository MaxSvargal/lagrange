> Superseded 2026-11-18 by `admit-every-gate-run-through-one-seat`: seat admission and its honesty checks move into the one admission path. Returned to draft; no task was ticked.

## Why

MEASURED 2026-11-14 on the owner's Mac. The local gate seat is one loopback
port, 127.0.0.1:46947, with a record in `~/.local/state/gatehouse/gate-46947`
(`packages/gatehouse/lib/gatehouse/heavy_run.ex`, `heavy_run/records.ex`).

- One `mix gatehouse.run precommit` held the seat for 85 minutes. It used 10
  minutes of CPU and printed nothing after its gettext step. It was very
  likely hung in a test.
- About 19 runs waited behind it, among them `mix openspec.check` in the
  pre-push hooks of `git push server`, one of which had waited 2h20.
- Each waiter printed the holder once, when it started, and the pid it named
  was stale ("all 1 held: ... pid 25007"). Nobody could see that the holder
  was silent.
- A second seat record (`gate-46846`) named a dead pid with no listener.
- Two lanes ran two precommits on the same worktree, and the two waited in
  turn. Lanes also shared log names such as `/tmp/claude-501/pc3.log`, so two
  runs' outputs mixed in one file.
- The load average reached 73 to 122. 4 028 RESHER tests took 2 813 s instead
  of the 390 to 617 s measured before.

`testing/FR-935` says a waiter prints "the holder's label, pid and directory"
once. That is true and not enough: a holder that is alive and silent looks
the same as a holder that is working, and a stale record looks the same as a
live one.

## What Changes

- **Holder liveness** (`testing/FR-935`, modified). The holder refreshes its
  record with the current step and the time of its last output. A waiter
  reprints the holder (pid, directory, step, silent minutes) every minute.
  Past a silence threshold (`GATEHOUSE_HEAVY_SILENT_MINUTES`, default 20) it
  reports "holder silent". It never kills the holder: stopping stays with the
  person or the orchestrator.
- **Stale records** (`testing/FR-935`, modified). A record whose pid is dead
  or whose port does not listen is removed by the next reader.
- **One run per worktree** (`testing/FR-1275`). A second gate run in a worktree
  that has one queued or running joins it or refuses with its pid. It never
  queues a duplicate.
- **Logs per run** (`testing/FR-1276`). A run writes its log under its own state
  path, named by worktree and run id, and prints that path. It does not write
  to a name the caller chose. The lane protocol skill tells lanes to read that
  path (`verification/FR-1258`).
- **Open question, proposal only: load-aware lanes.** See Open Questions.

## Evidence

- MEASURED 2026-11-22 on loop host dev1 (orchestrator's notes): one loop
  lane ran two identical molecule containers (`mix test --only
  local_play`, about 170 ansible plays) in one worktree at load 220 on 16
  cores, and other lanes' gates then timed out. The second run was not a
  gate run, so `testing/FR-1275` as written would not have joined it.
  `cut-the-orchestrators-load-found-on-1122` (`testing/FR-1488`) extends
  the join to any heavy test command an agent starts, keyed by tree and
  argv.

## Non-Goals

- Killing a silent holder. Detection only.
- The number of seats (`testing/FR-935`, `testing/FR-1231`) and the sizing of
  the load (`testing/FR-901`).
- Ordering of waiters and waiting by id: draft
  `queue-heavy-runs-and-wait-on-them-by-id` (`testing/FR-1239` to `FR-1241`).
  This change adds what a waiter sees and what a run leaves behind, and
  composes with that queue: a joined run is the same ticket there.

## Related drafts

Draft `speed-up-the-dev-loop` also modifies `testing/FR-935` (its text), and
`take-heavy-run-turns-across-a-hosts-products` adds `testing/FR-1231`. The
requested checks of `testing/FR-1094`, `coding-loop/FR-169` and
`coding-loop/FR-012` found them not in the approved specs: `FR-1094` is
`slim-the-docker-tier`, `coding-loop/FR-169` is
`record-agent-work-in-one-event-shape`, and `FR-012` of coding-loop does not
exist (`testing/FR-012` is about product tests and does not apply). Whichever
lands later rebases its `FR-935` text onto the earlier one.

## Open Questions

Load-aware lanes. When the local load stays above a threshold, gate runs of
lanes could go to the server's seats (3 heavy seats there).

1. **Manual only**: the orchestrator picks `--on server` per lane. Cheapest,
   keeps the orchestrator the single decision point, and does nothing about
   a lane started at the wrong moment.
2. **Automatic by load**: `mix gatehouse.run` reads the load average and, above
   `GATEHOUSE_REMOTE_LOAD` (for example 12 for 10 minutes), sends the run
   to the server and streams its output. Needs the worktree copied to the
   server, which differs from the local state and must be proven equal.
3. **Automatic by wait**: a run that has waited longer than a threshold for a
   local seat moves to the server. Triggered by the pain the person feels
   (waiting), not by a load figure that can be high and harmless.
4. **Do nothing**: with liveness and one run per worktree the 85-minute
   incident ends sooner by itself.

Recommendation, left for the owner: 3, after this change lands, because it
reuses the silence and wait figures this change makes visible. Nothing in this
change depends on the choice.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-935`, `testing/FR-1275`, `testing/FR-1276`.
- `verification`: `verification/FR-1258`.

## Impact

`packages/gatehouse` (`Gatehouse.HeavyRun`, `HeavyRun.Records`,
`Mix.Tasks.Gatehouse.Run`) and the shipped `lagrange-lane-protocol` skill.
