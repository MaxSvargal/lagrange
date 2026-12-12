## Context

`lagrange-lane-run` bundles the worktree's tree over the mirror's base
and pipes it to `lagrange-lane-gate REPO GATE` on one host. `lagrange-mix`
already walks an ordered host list with `--fallback`
(`files/lagrange-mix`, `remote()`), and the entry already judges a
fallback claim by its CPU (`files/lagrange-lane-gate`, `refusal()`).

## Decisions

- **D1. The spill decision is the client's, the CPU probe the
  receiver's.** The client spills on the primary's 75 (no seat, or busy
  for load) or 255; it never reads 130's CPU itself. The receiving entry
  reads `/proc/stat` at claim time, the same reading `lagrange-mix`'s
  fallback relies on. *Alternative:* a client-side probe over
  `lagrange-lane-gate REPO load`. Rejected: a second ssh per ask and a
  reading that is stale by the time the claim lands.
- **D2. No wait threshold before the spill.** The owner asked for a
  spill instead of a wait; each round asks the primary first, so 178 is
  filled whenever it has a seat. *Alternative:* wait N seconds on 178
  first. Rejected: it is the wait the owner removed.
- **D3. A seat's own result is final.** A run whose output names a seat
  (`lane-gate: seat N of`) ends with that seat's exit, 75 included, as
  `lagrange-mix` does; it never runs twice.
- **D4. 85% is a quota, not a second admission bound.** Admission stays
  at the 80% ceiling. The admitted unit gets
  `CPUQuota=(85 - B) x nproc %`, B read when it starts, at least one core,
  so the run cannot lift the host past 85% while the rest of its load
  holds. *Alternative:* a fixed quota. Rejected: on an idle host it
  wastes cores, and on a busy one it does not bound.
- **D5. Same tree.** The one bundle is sent to every host; 130's mirror
  is a forward target of the primary, so it holds the base.

## Risks

- A spilled run at 1 core when 130 rose past 85% between claim and start
  is slow, not refused.
- 130's lane-gate seats of `lagrange` must exist: `mix.env` already
  routes `lagrange` there.

## Forward review

### Related changes

`run-loop-checks-on-a-check-host` (`deployment/FR-455`), `admit-a-fallback-run-under-a-cpu-ceiling` (`coding-loop/FR-1919`, `deployment/FR-1677`), `admit-a-gate-run-by-cpu-pressure-and-free-memory` (`deployment/FR-1586`) and `bound-a-focused-run-and-send-it-without-a-build` (`testing/FR-1554`).

### Options

Two-way door: a host list of one is today's behaviour, so taking 130 out of `check_hosts` undoes the spill. Rejected: a client-side CPU probe (D1) and a wait before the spill (D2).

### Load and time budget

One more ssh claim to the next host per round when the primary refuses with 75 or 255; no extra probe. The quota is set once when the unit starts.

### Complexity

Linear in the check hosts, two today.

### Resource bounds

A spilled run is capped at `CPUQuota=(85 - B) x nproc %`, at least one core (D4); the bundle is built once and sent to each host asked.

### Recursion and re-entry

None: a round asks each host in order once; a run that reached a seat ends with that seat's exit and never runs twice (D3).

### Failure and degraded mode

Every host refusing leaves the client waiting on the primary as today. A run spilled at one core is slow, not refused.

### Security and tenancy

Unchanged: the same account's lane-gate seats on each host, over the ssh keys the role already installs.

### Public interface

`lane-run.env.j2` writes every check host in order instead of the first; `lagrange-lane-gate` sets the quota on an admitted fallback run.

### Observability

The run's output names the host and seat that ran it (`lane-gate: seat N of`).

### Second and third step

Spill by measured resources of the receiving host (`admit-a-lane-gate-run-by-measured-resources`); add more overflow hosts through `check_hosts`.
