## Context

The green proof of a main tip (`deployment/FR-258`, `deployment/FR-262`) holds the mirror's `lagrange-green.lock` for its whole run, so a run for a newer tip waits behind the older proof and then proves the newer tip alone. Meanwhile the older proof keeps a seat and its result is useless once the newer tip is proven.

## Decisions

### D1. A record of what lagrange-green proves

The helper takes a branch and a sha and leaves no mark telling a proof of `main` from a lane's, and unit names carry only the short sha. `lagrange-green` writes the full sha to `MIRROR/lagrange-green-proving` after a successful start and removes it when its own wait ends. Only that file names a proof that may be cancelled, so a lane's or a person's prepush is never touched.

### D2. Cancel before taking the lock

A new run reads the record before it waits on the lock, because the holder keeps the lock until its proof ends. When the record's sha is a strict ancestor of the mirror's current `main` tip (the run's sha when the mirror holds no `main`), it runs `"$helper" --cancel SHORT` and removes the record. The cancelled run's wait returns 130; it finds the record gone, exits 0 and writes no marker, so a person's `--cancel` (record still present) still writes the marker. A failed cancel, such as a proof that already ended, is ignored.

## Enforcement

- `deployment/FR-262/S6`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror and a stub helper.

## Next

Measured on the last proof of main on the 16-core server (over 2 h): setup, static steps and "packages compile alone" (starter product generate, test, release, boot) about 40 min; package suites up to 26 min (`lagrange_host`); the `integration_docker` host molecule tier 55 min; the browser tier spent its whole 55 min waiting for the machine heavy-run lock behind molecule. Two proofs (an older and a newer main) ran at once on separate seats, load average 21 on 16 cores, both slower.

Proposals, not part of this change:

- **(a) Browser tier beside molecule.** Give the browser tier a second heavy-run slot when cores and memory allow, or order it before molecule. The tier waited 55 min and the two then ran in sequence; overlapping them removes up to 55 min from the critical path, or all of the wait if ordered first and short. Touches `packages/gatehouse/lib/gatehouse/heavy_run.ex` (seat count and `GATEHOUSE_HEAVY_RUNS`), `packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs` (tier order and which tiers are heavy), `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` (`GATEHOUSE_HEAVY_RUNS` passed to the unit) and `docs/agents/testing-runs.md`.
- **(b) Reuse the starter build across proofs.** Key the "packages compile alone" starter product build (generate, deps, compile, release) by a hash of the packages' content and keep it between proofs, as `Ops.Lanes.seed_builds/2` does for lane builds. When the hash is unchanged the step takes minutes instead of part of the 40 min; a docs or spec-only landing saves nearly all of it. Touches `ops/lib/gates.ex` (the step and its `:writes` declaration), `ops/lib/starter.ex` (`Ops.Starter.check/2`) and the lane build seeding in `ops/lib`.
