## Why

The owner, 2026-11-27 (translated): "Ideally there are two trains: the current one runs the checks and the second one
fills up. A third appears only when the first failed its checks and retries, while the second has already started its
checks."

`coding-loop/FR-848` (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:3`) allows one train per
repository from its forming to the end of its landing, and "While a flight is live, no other train SHALL start its
prepush" (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:5`). A red train holds its entries until the
bisection of `coding-loop/FR-456` decides (`openspec/changes/keep-one-train-in-flight/specs/landing/spec.md:53`), and
the halves run one after another while the queue waits. The stopgap `~/orch/trainq.sh` of the orchestrator's account
does the same today (one flight per repository; its `TRAINQ_SPECULATE` runs only the cheap checks and the rehearsal set
of the next Lagrange train on the flight's tree, and gates it only after the flight lands; RESHER has no speculation).

Measured from the stopgap's `events.log` since 2026-11-26 00:00Z (MEASURED, orchestrator brief of 2026-11-27):

| repository | LANDED | RED | REQUEUED-HARNESS | median gate, LANDED | median gate, RED |
|---|---|---|---|---|---|
| Lagrange | 20 | 15 | 0 | 31 min | 28 min |
| RESHER | 3 | 15 | 6 (exit 137 at the VM ceiling) | 70 min | 33 min |

Every landed train after the first waited a full gate of the one before it: 20 Lagrange landings at 31 min each are
10.3 h of gates in a row. Each of the 15 Lagrange reds cost its own 28 min and then, for a train of more than one lane,
one gate per half, one after another (a red train of three lanes: 28 + 31 + 28 min before its green half lands and its
red half is known). The gate host 178 has 32 cores, 62 GB, 8 seats per repository row and `GATEHOUSE_VM_CEILING` of
8192 MB per VM, with load peaks near 46; its seat report (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:324`)
gives no memory figure, and the lane gate refuses a heavy run only on seats and load
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:917`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:935`), so a second gate started blindly
can push the host into the exit 137 that already requeued RESHER six times.

The RED lines carry no cause, so nobody can tell a red tree from the host's fault, a flaky test or a red base without
reading each log: reading the 33 RED lines of the stopgap since 2026-11-26 (17 Lagrange, 16 RESHER; the brief counts 15
red trains each) and their gate logs by the rule below gave Lagrange 16 real and 1 flaky, RESHER 15 real and 1 harness
(MEASURED with `trainq.sh redclass`, base not decidable for past lines).

The lane trainpipe-1127 built the four behaviours in the stopgap (`~dev1/lanes/trainpipe-1127-work/trainq-next3.sh`,
each behind a switch) and proved them in its sandbox: on 8 entries with one red lane the stopgap with all four lands the
7 green entries in 139 sandbox minutes instead of 228, 89 minutes (39 %) less for the same 173 gate minutes on the host
(1 s per minute, the measured gate lengths; see design.md, Evidence). This change moves them into the lander so the
stopgap can retire as `keep-one-train-in-flight` intends.

## What Changes

- **A pipelined next train (`coding-loop/FR-1582`).** While train N is in its prepush, the next train N+1 forms from the
  queue on N's `land/` tip (N's merged tree with its approvals, pushed before N's prepush), runs its checks there and
  then its own full prepush at once, on its own lane-gate seat. When N lands, N+1 pushes the base branch as a
  fast-forward over N once its prepush is green, with the push refusal handling of `coding-loop/FR-850`. When N ends
  any other way (red, held, requeued), N+1 is stopped, its result judges no entry, and its entries form again on the
  base branch under a new train name (or wait behind N's halves, `coding-loop/FR-1583`). A red N+1 is judged only once N
  landed. At most two trains of a repository are in their prepush at once; the express train of `coding-loop/FR-851`
  stays outside the count.
- **Parallel halves (`coding-loop/FR-1583`).** After a red train bisects (`coding-loop/FR-456`), both halves form at
  once on the base branch and run their prepush side by side (the third train of the owner's picture). The queue's next
  train forms speculatively on the first half per `coding-loop/FR-1582`. A half that finds the base branch moved by the
  other half is requeued as a moved base is.
- **A capacity guard (`coding-loop/FR-1584`).** A prepush that would be the second or third of its repository starts
  only when the gate host has a seat for a heavy run (the lane gate's own rule: one seat stays for light runs) and
  memory of `land: [gate_vms:]` (default 2) VM ceilings (`GATEHOUSE_VM_CEILING`, read, never lowered) plus the gate's
  reserve free, read without running mix there; otherwise it waits, logging the reason once. A reading that fails
  counts as no room. `land: [max_lanes:]` stays 3 (accepted SCR-002 of `keep-one-train-in-flight`).
- **Red classes (`coding-loop/FR-1585`).** Each red landing record and its log line carry `class`: `harness` for exit
  137, 124 or 75 of the gate (and a refused push), `flaky` when every failed test passed when the gate reran it alone
  and only test steps failed, `base` when every test that failed alone is red on the base branch at that seat (a
  person-kept ledger, or the same test red alone at that seat on the same base in a train of other entries), else
  `real`. `mix gatehouse.land status --reds` prints the count per day, repository and class.

## Spec change request (on `coding-loop/FR-848`, approved; not filed here)

`coding-loop/FR-848` says "at most one train in flight" and "no other train SHALL start its prepush". FR-1582 and
FR-1583 need "at most two trains of a repository in their prepush at once: the flight and either the next train on the
flight's `land/` tip, which pushes only after the flight landed, or the other half of a bisected train". Proposed
wording for the SCR: replace the sentence "While a flight is live, no other train SHALL start its prepush" with "While a
flight is live, at most one other train of its repository SHALL start its prepush: the next train on the flight's
`land/` tip (`coding-loop/FR-1582`) or the other half of a bisection (`coding-loop/FR-1583`), each under the capacity
guard of `coding-loop/FR-1584`". This lane edits no approved text; the SCR is a person decision, filed with the first
task that needs it.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` (the lander's flight record gains a second slot and a
  base), the train runner's push step (a base sha to wait for), `mix gatehouse.land status`.
- The gate host: up to two heavy runs of one repository at once, bounded by `coding-loop/FR-1584`; 178's load ceiling of
  the lane gate still applies inside the gate.
- The stopgap retires: its `TRAINQ_PIPE`, `TRAINQ_HALVES`, `TRAINQ_GUARD` and `TRAINQ_REDCLASS` are the reference.

## Risks

- **Memory of 178.** Two prepush runs of RESHER at once at 8192 MB per VM can reach the OOM killer that gave its six
  exit 137 requeues; `coding-loop/FR-1584` refuses the second run below 2 x 8192 + 6400 MB free, and a failing reading
  refuses it too. The gate sizes its lanes by free memory already (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1436`),
  so a second run that starts takes fewer lanes and runs longer.
- **Wasted gates.** A red N throws away N+1's gate (stopped, its seat freed after the gate's orphan time of 300 s). At
  the measured 15 red in 35 Lagrange trains, about 43 in 100 pipelined gates are void; the sandbox prices it (design.md).
  Two green halves cost a requeue of the second.
- **Base reds.** RESHER's 15 reds in 18 trains are mostly the tree's by the rule above; pipelining does not shorten a
  queue whose base is red.
