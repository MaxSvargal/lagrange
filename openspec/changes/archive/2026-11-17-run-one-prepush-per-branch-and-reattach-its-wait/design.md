## Context

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`
at `9b27016`, 267 lines:

- The supersede loop (after `acquire`) walks `active_units`, keeps units
  whose `prepush-<short>.branch` equals the new branch, and cancels those
  whose sha `merge-base --is-ancestor` the new one; every other unit is
  left running. Queued runs are not walked here; `deployment/FR-386` (approved, not
  built: `mix gatehouse.heavy` has no cancel or supersede) is to end
  queued ancestors.
- `PREPUSH_LOGS` is `lagrange_acct_logs` (`templates/prepush.env.j2`), one
  directory per account, shared by every `prepush-REPO.env`. The run files
  are keyed by the 8-character short sha and name no repository.
- The queue path, before `enqueue`, runs
  `rm -f prepush-$s.log prepush-$s.exit prepush-$s.verdict`. The admitted
  path, before `systemd-run`, runs `rm -f "$log" "$done_file" prepush-$s.run`.
  Neither checks for a live run of the same short sha.
- `--wait SHORT` polls the exit file and dies with "ended without writing"
  when the unit is gone and the file is absent.

## Decisions

### D1. A run key file and one lookup

The start writes `prepush-<short>.repo` beside `.branch`, holding
`PREPUSH_REPO`. One shell function, `live_runs REPO BRANCH`, prints the
short shas of the runs of that key that are live: an active unit, or a
`.queue` file with no `.exit` whose id `mix gatehouse.heavy status` lists
as queued or running. The sibling refusal, the `--supersede` cancel, the
same-sha attach and `--attach` all read it, so one key rule holds for the
four. A run written before this change has no `.repo` file and is read as
the account's first repository, which is the one the helper picks with no
`REPO` argument (`deployment/FR-360`).

### D2. The attach check comes before any file is touched

The same-sha check runs first on both paths, before the queue path's
`rm -f` and before `acquire`. It prints `attached to <short>` and the same handle lines the queue
path prints today, then waits as `--wait` does (D7). The sibling check runs inside `acquire`, so
two starts racing for one branch see each other.

### D3. `--attach` reads the newest branch file

`--attach [REPO] BRANCH` lists `prepush-*.branch` with that branch and the
`.repo` that matches, takes the newest by modification time, prints its
handle and then `exec`s the `--wait` path. `--wait` already reads only the
run's files and never writes them, so a killed caller leaves nothing behind
(FR-394/S3 holds it).

### D4. `--supersede` reuses `cancel_unit`

`--supersede` adds the sibling shas from `live_runs` to the cancel list
the ancestor loop already builds, so a superseded sibling ends exactly as
a superseded ancestor does. A queued sibling is ended through
`mix gatehouse.heavy cancel` (D6).

### D5. A sibling start is refused; only `--supersede` cancels it

A start whose sha is neither the live run's sha nor a descendant of it
exits 2 and names the run; the caller reruns with `--supersede` to cancel
it. Rationale: a refusal costs one rerun with a flag, while a silent cancel
can take a proof another caller still waits on. Decided by the owner,
2026-11-14 (standing permission 13).

### D6. The queue gains `cancel`

`mix gatehouse.heavy cancel ID [--note TEXT]` ends a `queued` ticket in
`Gatehouse.HeavyRun.Queue` with state `ended`, exit 130 and the note in its
log, and refuses, exit 2, a ticket that is `running`, `ended` or `lost`: a
running prepush is stopped through its unit by `cancel_unit`. `wait` on a
cancelled ticket returns 130 as it returns any ended exit. The queued
supersede of `deployment/FR-386` (`queue-heavy-runs-and-wait-on-them-by-id`,
its design D7) needs the same act; whichever change lands first builds it,
and the other calls it.

### D7. A same-sha start attaches and exits as the run exits

A start of a sha whose run is queued or running is not an error: it
prints `attached to <short>` with the handle, runs the `--wait` path on
that run and exits with its exit code, for every branch including `main`.
Rationale: a same-sha start is a lost caller trying again, and handing it
the run's own result lets it go on as if it had never been lost. Decided
by the owner, 2026-11-14 (standing permission 13).

## Reuse record

- `cancel_unit` and the `superseded by` note: adopted for `--supersede`.
- The `--wait` path: adopted unchanged under `--attach`.
- `acquire`, the start lock: adopted as the sibling check's guard.
- `mix gatehouse.heavy status`: adopted to read a queued run as live.
- `Gatehouse.HeavyRun.Queue` ticket states and `wait`: extended with `cancel` (D6), which the queued supersede of `deployment/FR-386` reuses.
- A per-repository logs directory: considered and rejected; it moves every
  existing log path the seats, the verdict rows and
  `mix gatehouse.passed.import --from` read.

## Risks / Trade-offs

- [A caller amends and starts again] → exit 2 with the exact `--supersede`
  hint; one rerun.
- [A stale `.queue` file for an ended entry] → `live_runs` asks the queue,
  so a dead entry is not live.
- [8-character short shas collide across repositories] → the `.repo` key
  makes a collision visible as a different repository; a same-short
  different sha in one repository is read as the same sha, as today.

## Evidence

MEASURED 2026-11-14 on the RESHER loop host (orchestrator's report): two
prepushes of one branch ran at once, and a caller that lost its session
could not find the run it had started. MEASURED 2026-11-14 in this
repository at `9b27016` by reading `lagrange-prepush`: the two `rm -f`
lines on a same-sha start, the ancestor-only supersede, and run files
that name no repository. Records: `docs/agents/measurements.md`.
