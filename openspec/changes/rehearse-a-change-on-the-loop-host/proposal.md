## Why

On 2026-11-15 four lanes could not pass the local `loop.rehearsal` gate:
overflow-autonomy, beam-schedulers, admit-by-load and fewer-tool-calls
(change `raise-the-loop-bash-timeout`). Two local faults caused it:

- The agent CLI is not signed in on the dev machine ("export
  CLAUDE_CODE_OAUTH_TOKEN").
- The rehearsal database is unmigrated: Postgrex `column i0.target does
  not exist` on `items`, after `keep-rehearsal-runs-out-of-the-loop-database`
  gave rehearsals their own database.

Each time the orchestrator ran a hand script on dev1,
`~/loops/rehearse-lane.sh LANE CHANGE`, under `systemd-run --user -p
EnvironmentFile=~/.config/lagrange/loop.env`. It fetches the lane, runs
`mix lagrange.loop rehearse`, commits `rehearsal.txt` and pushes. No
`lagrange_host` role carries that script. `derive-gate-records-on-the-proven-tree`
(landed) re-derives a stale record on the host, but a new change still
needs its first record, and both failures above show up minutes into a run.

The gate that failed reads `rehearsal.txt` as described at `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:4`.

## What Changes

- **`mix lagrange.loop rehearse CHANGE --on HOST`** pushes the lane to the
  host, runs the rehearsal there with the loop's signed-in CLI, and brings
  the record back as one commit of `rehearsal.txt` on the lane
  (`coding-loop/FR-473`). The push is to the lane branch on the host's
  mirror; it never touches main.
- **The host side is a file of the `loop_host` role**,
  `lagrange-rehearse`, installed with the role and run under the loop's
  environment file. It fetches the lane, runs the rehearsal, commits and
  hands the record back. No hand script remains.
- **A local rehearsal checks first** (`coding-loop/FR-474`): the CLI's
  sign-in and the rehearsal database's schema, in under a second, before
  any worktree or scratch repository is made. On failure it exits non-zero
  with the cause and names `--on HOST` as the way out.

## Non-Goals

- Signing in for the person or storing a token. Sign-in is read, not set.
- Migrating the rehearsal database on the person's machine; the check
  names the fault and the host route.
- A new rehearsal mode. The scratch repository, the sandbox and
  `rehearsal.txt` are those of `coding-loop/FR-246` and `FR-378`.
- Pushing anything beyond the lane branch.

## Relation to batch-the-tasks-that-need-a-signed-in-cli

That approved change (0 of 5 tasks done) adds `mix lagrange.loop doctor`
and the agent callback `auth_status/1`, a sign-in check measured at 231 to
273 ms. The local check here is the same question, so it SHOULD call
`auth_status/1` rather than add a second probe. This change therefore
depends on it (`depends_on`) for that callback only. If it lands first,
task 1.1 adds a minimal `auth_status/1` for `Agent.Cli` and the other
change keeps its own scope. The two otherwise do not overlap: doctor
reports preconditions for a loop start; this change routes a rehearsal.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-473` and `coding-loop/FR-474` (added).

## Metric

- Lanes blocked on `loop.rehearsal` per day: 4 on 2026-11-15; target 0,
  falsified by one lane whose rehearsal gate failed on a sign-in or schema
  cause (`coding-loop/FR-474/S1`).
- Local failure time: minutes into a run today; target under 1 second for
  the check.

## Impact

- lagrange_loop: `Mix.Tasks.Lagrange.Loop` (`--on`), a preflight check
  beside `Lagrange.Loop.Preflight`, the rehearsal database schema probe.
- lagrange_host: `loop_host` role file `lagrange-rehearse`, its unit
  wrapper and a role test.
- Depends on `batch-the-tasks-that-need-a-signed-in-cli` (sign-in
  callback) and `keep-rehearsal-runs-out-of-the-loop-database` (the
  database being probed).
