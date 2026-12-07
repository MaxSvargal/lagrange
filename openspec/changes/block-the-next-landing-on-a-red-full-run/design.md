## Context

See proposal.md for the motivation. This section records what exists.

**What runs after a push today.** `Ops.Canary` runs the products' builds in
the background after a trunk push lands (`speed-up-the-dev-loop` Decision 6,
`testing/FR-295`). It waits for the remote's `main` to be the pushed head
for at most ten minutes, takes a heavy-run hold and writes `tmp/canary/<sha>.log`
and a ledger row. The canary is a gate step in `ops/lib/gates.ex`. No run
checks the recorded passes with no keys.

**What a pass is.** The store records a pass under a key over the test's
closure (`testing/FR-003`), and `prepush` runs only files whose key has no
pass. Three drafts narrow keys further or key a scenario over fewer inputs:
`speed-up-the-dev-loop` (`testing/FR-1041`, `FR-1072`),
`key-tests-over-the-lock-rows-they-reach` and `slim-the-docker-tier`. The
saving of each is real only if a wrong key is found soon after it lets a
broken tree through.

**Where landings happen.** `land-every-lane-through-one-queue` adds one
lander per repository (`coding-loop/FR-155`) that lands queued branches in
order. A push to `main` is read by `.githooks/pre-push`, a protected path
that this change cannot edit.

**Where the server fits.** The loop runner runs on a server with no
credentials of the owner's tools (`run-the-loop-the-same-on-every-host`). A
suite run there is keyless by construction, and the run does not compete
with the owner's machine.

**Cost to expect.** The keyless full suite runs every test file, the Docker
and Molecule tiers included. The 2026-11-06 baseline for the gate is 37
minutes, of which the `affected` step was 26.6 (MEASURED 2026-11-06, one
`mix prepush`). Task 1.1 measures the full suite on the server before any
rule here lands, since the length of a run decides how many heads one run
covers.

## Goals / Non-Goals

**Goals:**

- A keyed pass that was wrong is found within one full run, not by luck.
- A red `main` stops the next landing, so no lane inherits a failure it did not
  cause.
- A person reading the failure knows which commits to look at.
- A broken block never traps a person: it can be fixed through, reverted
  through or cleared.

**Non-Goals:**

- A full run inside a gate. The run is after the push.
- Blocking pushes to other branches.

## Decisions

### 1. The result is a note on the head, pushed to the remote

`mix lagrange.full_run [SHA]` writes a git note under
`refs/notes/gatehouse-full-run` on the head it ran: a small key-value text
holding the status, the last green head, the number of files run, the tiers
not run and the failing files with their first failure line. The server
pushes that ref. Every checkout reads it with `git fetch origin
refs/notes/gatehouse-full-run:refs/notes/gatehouse-full-run` and `git notes
show`.

The notes ref is the one channel both ends already share: the owner's
checkout and the server's runner both talk to the remote, and neither needs
the other's disk. A note is attached to the commit, so a rebase or a
reset cannot carry a result to a different tree.

Considered: a file in the common git directory, as the canary ledger does.
Rejected, because the server's disk is not the owner's. Considered: a
status file committed to `main`. Rejected, because the result of a head
cannot be in that head, and a commit per run would itself be a landing.

### 2. The runner starts a run when `main` moves past the last note

The loop runner already ticks. On a tick it runs `git fetch`, reads the
newest head of `origin/main` and, when no note exists for it and no run is in
progress, runs `mix lagrange.full_run SHA` in a detached worktree at that
head with a heavy-run hold. A run started while another is in progress is
not queued; when it ends the same tick logic sees the newest head and
starts one run. That is what makes B and C one run (`gates/FR-010/S3`).

The `last green` of a run is the newest head on the first-parent history of
`SHA` that has a `green` or `warned` note. The range is `last_green..SHA`.

Credentials are scrubbed by building the test environment from an
allowlist (`PATH`, `HOME`, `MIX_*`, `LANG` and the keys the kit sets for
itself), not by deleting names from the inherited one. A deny list misses
the next variable someone adds. A tier whose registry entry in `ops/tiers.exs` carries `needs:` (a real
Caddy socket, a payment provider's credentials, the network) is excluded
and counted, and the note names it.

### 3. The block is a function of the notes, with no state of its own

`Gatehouse.MainRed.status(root)` fetches the notes, walks the first-parent
history of `origin/main` from its head, and returns:

- `:clear` when the nearest note is `green` or `warned`;
- `{:red, red_head, last_green, notes}` when the nearest note is `red`;
- `{:unknown, cause}` when the notes ref or the remote cannot be read.

The lander calls it before it takes each entry. No flag file exists to
become stale. A `--fixes HEAD` entry is allowed when `HEAD` equals the red
head, and the block ends when a later note is not `red`. A person's clear
(`mix gatehouse.main_red clear`) is the one piece of state: a ledger row
naming the red head, which `status/1` treats as a green note for that head
and no other. A new red head blocks again.

`{:unknown, _}` lands with a warning. A block that depends on a network
read would trap a person offline for a defect the platform can tolerate, and
the next full run still stops the landing after it comes back.

Considered: blocking only the lander and not a manual push. A manual push to
`main` goes through `.githooks/pre-push`, a protected path; task 4.3 leaves a
patch for a person that calls the same check.

### 4. A test that passes alone is a warning, not a block

The run reruns a failed file alone as `testing/FR-1006` says (three times by
default). A file that passes alone each time is `passes alone` and makes
the status `warned`.
A `warned` head does not block a landing and is reported in the next
prepush. A file that fails alone is a real failure.

### 5. The Molecule backstop is one of the files, not a second run

The full suite runs every file with no keys on every head, so a separate
Molecule run on a cadence would repeat it. The withdrawn
`report-what-the-canary-and-molecule-keys-miss` proposed one; its
contradicted-pass rule is `gates/FR-013` here, made red. A head the full
suite did not cover, as when the server is down, is reported by
`gates/FR-011` after 24 hours with the command that produces a note.

### 6. The failure text is one table row

The refusal ends with the `fix:` line for `main_red.refused` in
`priv/refusal_fixes.tsv`, so the text is edited in one place and the
friction ledger (`Gatehouse.Refusal.friction/1`) counts it. A second key,
`main_red.cleared_by_loop`, answers a loop actor's attempt to clear.

### 7. The heavy tier runs from scratch (`testing/FR-1131`)

`slim-the-docker-tier` makes the gate's heavy tier cheaper with
shortcuts: a baked image, pre-created clusters, a fact cache, fast SSH
settings and fewer replays. The full run turns every one of them off:
`docker build --no-cache` on the bare stage, clusters created at run time,
no fact cache, the host converge's SSH settings, and the replays
`testing/FR-1122` moved out. It is the one place each snapshot meets the
real thing, so a shortcut that hides a fault is caught as a contradicted
pass on the next full run. Cost: one serial Docker pass (about 2230 s
MEASURED 2026-11-09 in `slim-the-docker-tier`'s design, less with
`testing/FR-1094` turns) per full run, on the loop host, off the push
path. Before those shortcuts land there is nothing to turn off, and the
run adds only the container drills.

## Reuse record

| Candidate | Use |
|---|---|
| `Ops.Canary` (after-push wait, hold, ledger row, log) | adopted as the model; `Ops.FullRun` reuses its landing wait and its heavy-run hold and does not call it |
| `report-what-the-canary-and-molecule-keys-miss` (withdrawn draft) | its contradicted-pass rule adopted as `gates/FR-013`; its push record not adopted, the full run reads `origin/main` |
| `Gatehouse.Tests.Lanes` and `mix gatehouse.lanes` | adopted as the way to run every lane; the full run points `store:` at an empty directory, so no pass is read, and copies none back |
| `Gatehouse.HeavyRun.hold/2` | adopted |
| `testing/FR-1006` rerun-alone classification (`spend-fewer-heavy-runs`) | adopted for `warned` |
| `Ops.Tiers.entries/0` and its `needs:` text | adopted for the keyless exclusion |
| `Gatehouse.Refusal` and `refusal_fixes.tsv` | adopted for the fix line |
| `Gatehouse.Friction` | adopted through `Refusal.friction/1` |
| `coding-loop/FR-155` lander | adopted as the place the block is read |
| `Gatehouse.Actor` | adopted to refuse a loop actor's clear |
| `Gatehouse.Catches` ledger | adopted for the clear's row |
| `mix gatehouse.run revert` / bisect | not adopted; a revert is an ordinary `--fixes` landing |
| `revert-a-red-base-and-stop-on-cost` | not adopted; deferred there, and this change needs no automatic revert |

## Risks / Trade-offs

- **The block can stop a lane over a test that has nothing to do with it.**
  That is the intent: it is red for everyone. The refusal names the range
  and the failing files, and a fix or revert is allowed through at once.
- **A long full run delays the news.** The note covers all heads since the
  last green, so a long run names a wider range. Task 1.1 measures the run
  before this lands, and a run over an hour is reported in the plan.
- **A Docker tier that fails under load blocks the trunk.** Rerun-alone makes a test that
  passes alone `warned`, and the counted `passes alone` files go to the
  flake ledger.
  A tier that fails alone for load is still a real failure of the machine.
- **The server stops.** No note appears; the lander warns after 24 hours and
  blocks nothing. A missing run is visible and does not stop work.
- **A person clears a real failure.** The ledger row holds the reason, and the
  next run is still red.

## Enforcement

`gates/FR-010` to `gates/FR-013` and `testing/FR-1131` are tested in `ops/test/full_run_test.exs`,
`ops/test/full_run_molecule_test.exs` and
`packages/gatehouse/test/gatehouse/main_red_test.exs` and
`main_red_report_test.exs`, over a local bare remote, fixture packages and
fake runners. No test needs a server or a credential. The patch for
`.githooks/pre-push` is checked by the same test that checks
`pre-push.patch` of `speed-up-the-dev-loop`.

## Open Questions

None blocking. For the person:

- The block reads `--fixes` from the queue entry, which the lander
  (`land-every-lane-through-one-queue`) owns. If that draft changes the entry's
  fields, task 3.1 follows it.
- Whether a `warned` head should also block is a choice made in
  Decision 4: it does not.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): of
the gate time of 2026-12-05, 77% ended not green and `red_agent` held 13.7
hours. The owner asked the same day for the full suite after each landing,
with the culprit found automatically; the search and the repair item are
`deployment/FR-1585` of `eject-a-landings-culprit-by-its-failing-tests`.
