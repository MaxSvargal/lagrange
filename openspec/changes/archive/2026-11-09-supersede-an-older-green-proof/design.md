## Context

The green proof of a main tip (`deployment/FR-258`, `deployment/FR-262`) holds the mirror's `lagrange-green.lock` for its whole run, so a run for a newer tip waits behind the older proof and then proves the newer tip alone. Meanwhile the older proof keeps a seat and its result is useless once the newer tip is proven.

## Decisions

### D1. Supersede inside the running proof

`lagrange-green.service` is one oneshot unit whose loop runs `lagrange-green` calls one after another, and `PathChanged` on an active unit starts nothing, so a second `lagrange-green` never runs beside the first. The check therefore lives in the run that holds the proof: it starts `"$helper" --wait SHORT` in the background and, every `LAGRANGE_GREEN_SUPERSEDE_POLL` seconds (30), compares the mirror's `main` with the sha it proves. Only the proof this run waits on can be cancelled, so a lane's or a person's prepush is never touched and no record file is needed.

### D2. Cancel, write nothing, exit 0

When `main` is a strict descendant of the sha, the run calls `"$helper" --cancel SHORT`, reaps the waiter, writes no marker and exits 0. The service loop reads the new request and proves it. A `main` moved to a non-descendant, or equal to the sha, does not cancel. A cancel by a person still returns 130 to the waiter and writes the marker. The busy-seat retry is unchanged.

## Enforcement

- `deployment/FR-262/S6`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror and a stub helper.

## Next

Measured on the last proof of main on the 16-core server (over 2 h): setup, static steps and "packages compile alone" (starter product generate, test, release, boot) about 40 min; package suites up to 26 min (`lagrange_host`); the `integration_docker` host molecule tier 55 min; the browser tier spent its whole 55 min waiting for the machine heavy-run lock behind molecule. Two proofs (an older and a newer main) ran at once on separate seats, load average 21 on 16 cores, both slower.

Proposals, not part of this change:

- **(a) Browser tier beside molecule.** Give the browser tier a second heavy-run slot when cores and memory allow, or order it before molecule. The tier waited 55 min and the two then ran in sequence; overlapping them removes up to 55 min from the critical path, or all of the wait if ordered first and short. Touches `packages/gatehouse/lib/gatehouse/heavy_run.ex` (seat count and `GATEHOUSE_HEAVY_RUNS`), `packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs` (tier order and which tiers are heavy), `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` (`GATEHOUSE_HEAVY_RUNS` passed to the unit) and `docs/agents/testing-runs.md`.
- **(b) Reuse the starter build across proofs.** Key the "packages compile alone" starter product build (generate, deps, compile, release) by a hash of the packages' content and keep it between proofs, as `Ops.Lanes.seed_builds/2` does for lane builds. When the hash is unchanged the step takes minutes instead of part of the 40 min; a docs or spec-only landing saves nearly all of it. Touches `ops/lib/gates.ex` (the step and its `:writes` declaration), `ops/lib/starter.ex` (`Ops.Starter.check/2`) and the lane build seeding in `ops/lib`.
