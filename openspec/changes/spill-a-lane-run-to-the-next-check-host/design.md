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
