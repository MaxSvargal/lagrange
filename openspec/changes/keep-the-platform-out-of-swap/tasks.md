## 1. Graders

- [ ] 1.1 Write the frozen grader `contract/confinement_swap_bounds_test.exs` (FR-387/S1–S3), tagged `@describetag scenario:` with each id, rendering the confinement drop-ins for 7941 MB with 8192 MB and 1024 MB of swap and running `swap_and_oom` in `--check` against a fixture cgroup. Verify each fails on main for the reason its scenario names (`mix test` on the file).
  - {no-behavior: tests only}

## 2. Bounds

- [ ] 2.1 Add `lagrange_platform_swap_max_mb` (1/32) and `lagrange_tenants_swap_max_mb` (1/16) to the role defaults; write `MemorySwapMax` from them in `product.slice-20-memory.conf.j2` and `postgresql-memory.conf.j2` (D1); update `molecule/cohost/vars/host.yml`. Verify FR-387/S1 passes; fault-inject by writing `lagrange_swap_max_mb` for the platform cluster, and FR-387/S1 must fail.
- [ ] 2.2 In `swap_and_oom.yml`, refuse in `--check` when the four bounds sum past the swap file's size, naming each and the size (D2). Verify FR-387/S2 and FR-017/S5 pass; fault-inject by dropping the sandbox slice from the sum, and FR-387/S2 must fail.
- [ ] 2.3 Confirm a lowered bound reloads without a restart. Verify FR-387/S3 passes in the confinement Molecule scenario.

## 3. Close

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`. Verify both exit 0.
