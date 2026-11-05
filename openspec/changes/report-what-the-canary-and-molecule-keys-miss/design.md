## Context

- `speed-up-the-dev-loop` (on `lane/speed-plan`, landing first) Decision
  6 moves the non-blocking canary after the push: `.githooks/pre-push`
  starts `mix lagrange.canary --after-push SHA` detached, the run polls
  `origin` until `SHA` lands, holds the heavy-run lock, writes
  `tmp/canary/<sha>.log` and a ledger row, and the next `mix prepush`
  prints the last landed head's row (`testing/FR-295`).
- Its Decision 7 keys each Molecule file over its scenario's inputs
  through `LagrangeHost.Molecule.reaches/3` (`testing/FR-1072`), with
  passes in the per-file tier store of `testing/FR-1040`.
- `share-the-machine-between-heavy-runs-and-agents` queues heavy runs in
  order with `landing` first; the full run is a `run`.

## Decisions

### D1. A push record makes the absence visible

The canary row is written at the end of a run, so its absence alone
cannot tell "still running" from "died". The hook writes
`<git-common-dir>/lagrange/canary/<sha>.json` (head, time, pid, `ps -o
lstart=` start time) before it starts the detached run, and the run
rewrites the pid once it is the detached process. The common git
directory, not `tmp/`, so every worktree reads one set of records, as
the verdict record of `land-every-lane-through-one-queue` does.

The gate takes the newest record whose head is an ancestor of, or
equal to, `refs/remotes/origin/main` (`git merge-base --is-ancestor`),
after the fetch it already does. Its row, a live pid with the same
start time, or neither: result, running, absent. The pid and start
time pair is the same liveness test the heavy-run queue uses.

Rejected: polling for the row from the hook until it appears (the hook
has exited by then); writing an `absent` canary row from the gate
(Q2 in the proposal: a later real run would then compete with it).

### D2. The full run follows the canary in the same process

The detached run already holds the heavy-run lock after a landed push,
so the full Molecule run goes after the canary in the same hold and
needs no second trigger. The state is
`<git-common-dir>/lagrange/molecule_full.json` (last head, time,
outcome, landings since). The canary run increments the count for each
landed head and runs the full run when due. A run killed partway
records nothing and so stays due.

The full run calls `mix test.tiers` for each package with a
`{:scenario, fallback}` tier with keys ignored (an option the tier
runner takes, or `--force` where it exists), reads which files had a
pass under their current key before the run, and compares. A
contradicted pass is removed through the store, so the next gate's key
lookup misses and the file runs, which is the only rerun that matters.

### D3. The defaults

N = 10 and 24 hours: proposal Q1. 48 hours for the overdue warning is
twice the period, so one quiet day does not warn and two do.

## Reuse record

- `ops/lib/canary.ex` and `mix lagrange.canary --after-push` from
  `speed-up-the-dev-loop`: extended, not replaced.
- The tier store and key function of `testing/FR-1040` and
  `testing/FR-1072`.
- The ledger and its `warned` outcome (`testing/FR-923`).
- `Gatehouse.HeavyRun.hold/2` for the full run's hold.

## Enforcement

- `gates/FR-004`: `ops/test/canary_absent_test.exs`, over a temporary
  repository with a bare `origin`, fake push records and real child
  processes for the live and reused pid cases.
- `gates/FR-005`: `ops/test/molecule_full_test.exs`, over a fake tier
  runner that fails chosen files, a temporary store and a clock seam.

## Risks / Trade-offs

- [Records accumulate] one small JSON file per trunk push. The gate
  removes records older than 30 days whose head has a row.
- [A busy day's full runs] at more than 10 landings a day the count
  triggers more than one full run; each holds the lock. Task 1.3's
  measurement sets N against that.

## Migration Plan

The push record and the three-way report first, then the full run and
its report, then the measurement. No consumer is touched.

## Open Questions

None blocking. The proposal's Q1 to Q3 carry recommended defaults,
pending the orchestrator, and the tasks follow them.
