## Why

Measured 2026-12-07T23:00Z on host 178, loop store `lagrange_loop_gate`: six
RESHER changes (156, 196, 220, 223, 226, 227) have not moved since
2026-11-19..11-24. Their loops (e.g. `12c7150f`, `2eb8f73a`) ended `waiting`
on asks raised on the retired dev1 host, whose slots lay under
`/home/dev1/loops/_loop/slots/resher-95382337`. On 178:

- `answer RUN TEXT` fails three times: `could not make directory
  /home/dev1/loops/_loop/slots/resher-95382337: permission denied`. The
  answer re-adds the worktree at the recorded path
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5943`, the
  `coding-loop/FR-375` branch of `restore_worktree`, through
  `packages/lagrange_loop/lib/lagrange/loop/worktree.ex:68`).
- `stop --loop ID --release` and `reap --loop ID` refuse: `already ended
  waiting; nothing to stop`
  (`packages/lagrange_loop/lib/lagrange/loop/stop.ex:149`).
- `resume --change C` lifts 0 holds and `run C` is refused while the open
  ask binds the change.

No command frees a change whose waiting run lives on a host or slot root that
is gone, so the loop can never move these changes again.

## What Changes

- **`coding-loop/FR-2237`: an answer to a waiting run whose recorded worktree is gone and outside this host's slot pool takes a slot here from the kept work, else ends the run `abandoned` and gives its keys back.**
- **`coding-loop/FR-2239`: `stop --loop ID --release` on a loop that ended `waiting` ends its waiting runs `abandoned`, closes their asks and finishes the loop `stopped`.**
- `abandoned` is a new end state of a task run and a new loop outcome.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2237 (added), coding-loop/FR-2239 (added).

## Non-Goals

- A host with no slot pool keeps `coding-loop/FR-375` (re-add at the recorded path).
- Moving kept refs between hosts; the refs must already be in the repository the answer runs in.
- `reap` of a loop that ended; `stop --release` is the one command for it.

## Metric

- Changes held by a loop that ended `waiting` on a gone host: 6 now, 0 after one `answer` or `stop --release` each.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `stop.ex`, `inbox.ex`, `store/task_run.ex`, `store/loop.ex`, `store/loop_move.ex`.
- `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`: the tests of free-a-waiting-run-whose-host-is-gone.
