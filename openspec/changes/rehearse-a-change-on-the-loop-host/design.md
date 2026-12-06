## Context

See proposal.md, Why. Today a rehearsal is `mix lagrange.loop rehearse
CHANGE...` in the caller's checkout. On dev1 the loop env file holds the
CLI's sign-in and the database is migrated, so the same command works
there; the orchestrator reached it by hand.

## Goals / Non-Goals

**Goals:** one command from a lane to a committed record, local or on the
host; a local failure that is fast and names the way out.

**Non-Goals:** changing what a rehearsal measures.

## Decisions

- **D1. Probe before any work.** The local check runs `auth_status/1` (one
  CLI call, about 250 ms) and reads each AshPostgres resource of
  `Lagrange.Loop.Store` through Ash (`Ash.Query.limit(1)`, no migration);
  the first read that fails names its table and the Postgres cause. Both
  run in parallel and the total stays under 1 second.
  *Alternative:* try the rehearsal and parse the failure. Rejected: that is
  the minutes-in failure. *Changed 2026-11-16:* an `information_schema`
  query was the first plan; it is raw SQL in lib, which the `raw_ecto`
  source rule forbids, and an Ash read checks the same columns.
- **D2. The host file is a role file.** `lagrange-rehearse LANE CHANGE`
  ships in `loop_host/files/` beside `lagrange-prepush`, starts under
  `systemd-run --user` with the loop unit's `EnvironmentFile` and its
  `Environment` (the loop unit sets `PATH`, which holds the agent CLI;
  the environment file holds no `PATH`: a transient unit with the file
  alone failed with "claude is not on PATH" on dev1 on 2026-11-15), and
  writes one exit file like the prepush unit. The local command waits on it.
- **D3. The record returns as a lane commit.** The host commits
  `rehearsal.txt` on the lane in its mirror and the local command fetches
  that commit into the lane. Nothing is pushed to main, and the person's
  worktree is not touched while the run is active.
- **D4. HOST is a name from the `handback:` section of `.gatehouse.exs`**
  (its remote name, such as `server`, or its account, such as `dev1`),
  never an address, so no host detail lives in the command line.
  *Changed 2026-11-16:* the `lagrange_host` registry was the first plan; it
  holds no loop host in this repository, and `lagrange_loop` does not
  depend on `lagrange_host`.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206):
Lagrange has `mix lagrange.loop rehearse` and `mix lagrange.loop run
--dry-run`, but approval requires neither, and RESHER made 143 commits about
SCRs or change requests in the 7 days before. The run on the loop host this
change adds is where the approval rehearsal of the draft
`rehearse-a-change-before-it-is-approved` (`coding-loop/FR-2060`) runs.
