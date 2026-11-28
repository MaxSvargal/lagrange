## Context

Pins read: Lagrange main `c75688f9c`. `lagrange-lane-gate REPO heavy VERB` runs in the first seat's clone, whose dependencies are the last run's while its checkout is back at the base (`deployment/FR-457`). The clone's `_build/test` holds gatehouse's beams from the last run that built it. `Mix.Tasks.Gatehouse.Heavy` prefers `MIX_ENV=test` (`./mix.exs:29`), so a `mix gatehouse.heavy` first compiles the root project and its path deps when the checkout changed.

## Goals / Non-Goals

**Goals:** a seat report that answers in seconds whatever the clone's build state; the stores present after a converge; a tie that follows the operator's rule.

**Non-Goals:** see proposal.

## Decisions

### D1. Answer from the built beams, not from a compile

The report needs only `Gatehouse.HeavyRun.Seat` and its modules: it reads ticket files, the duration history and the load, and it reads no lock. `elixir -pa EBIN -e EXPR` loads them without Mix. EBIN is `$LANE_GATE_CLONE/_build/test/lib/gatehouse/ebin`. The entry runs it from the clone, so `Gatehouse.Config.root/0` finds the clone, and exports the row's environment as the `mix` path does.

- **Rejected: precompile in the role.** The converge already compiles once per lock stamp (`lane_gate.yml:65-90`). The next gate run checks the clone out at another sha and leaves the build stale, which is how this happened. A cron or a post-run compile would add a second writer of `_build` beside the runs.
- **Rejected: a new Mix-free escript.** More code than one `elixir -e` line over a function that already exists and is already tested.
- **Rejected: parsing ticket files in shell.** It would restate `Seat.report/2`, which the router parses.

The beams may be one run old. The report's inputs are queue files and load read at call time, so the answer is current; only a change to `Seat.report/2` itself shows one run late.

When the ebin directory is missing (a clone never built) the entry takes today's `mix` path, whose fallback for a stale lock stays. When the `elixir` call fails, the entry prints its stderr and exits with its status, as the `mix` path does.

### D2. The role makes the six stores

A loop over `passes skipped failed durations steady steps` after each of the two tasks that make `<repo>.passes`, with owner `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775. The seat's `mkdir -p` (`lagrange-lane-gate:704-711`) then finds them and only links. `lagrange-prepush:429` does the same and is unchanged.

- **Rejected: widening the seat's right to create.** The directory is the mirror owner's on purpose (`deployment/FR-263`).

### D3. A tie goes remote

`Enum.min_by` key becomes `{finish, where == :local, -free(report)}`: equal finish times put a remote seat first, then the seat with more free cores. The operator's rule of 2026-11-22 is the reason: checks agents run in loops run on the CI host next to the sandboxes, and the Mac is the operator's. A transport measure of 0 (no samples) makes a remote seat's finish equal to the local one's for the same history, so the tie is the common case.

- **Rejected: a transport penalty.** A guess; the measured median already enters the sum.

## Reuse Record

- `Gatehouse.HeavyRun.Seat.report/2` and `text/1`: called unchanged.
- `lane_gate.yml` and `prepush.yml` directory tasks: extended with a loop, not a new role.
- `Route.decide/4`: one key changes.
- `loop_host_lane_gate_warm_test.exs` stubs: reused; the stub `elixir` is new.

## Enforcement

- `loop_host_lane_gate_warm_test.exs` grades `deployment/FR-544`, `loop_host_lane_gate_stores_test.exs` `deployment/FR-545`, `heavy_route_test.exs` `testing/FR-1488`. All run in `mix precommit` of their packages.

## Risks / Trade-offs

- A built ebin from before a format change of `Seat.report/2` answers in the old format for one run. The router's parser ignores unknown keys and treats a missing one as no answer.
- A compile running in the clone while the report loads beams: a half-written beam fails the call, the entry exits with its status and the router goes local as it does now.

## Migration Plan

Converge the CI host once.

## Open Questions

None.
