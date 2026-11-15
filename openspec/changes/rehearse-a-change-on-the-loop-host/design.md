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
  CLI call, about 250 ms) and one query of the rehearsal database for the
  columns the loop's resources need (`information_schema` read, no
  migration). Both run in parallel and the total stays under 1 second.
  *Alternative:* try the rehearsal and parse the failure. Rejected: that is
  the minutes-in failure.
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
- **D4. HOST is a name from the host registry** (`lagrange_host`), not an
  address, so no host detail lives in the command line.
