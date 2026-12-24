## 1. Graders

- [x] 1.1 Write the frozen grader `test/confinement_swap_bounds_test.exs` (FR-396/S1–S4), tagged `@describetag scenario:` with each id, rendering the confinement drop-ins for 7941 MB with 8192, 2048 and 1024 MB of swap and a fixture co-hosted product slice and running `swap_and_oom` in `--check` against a fixture cgroup. Verify each fails on main for the reason its scenario names (`mix test` on the file).
  - {no-behavior: tests only}

## 2. Bounds

- [x] 2.1 Add `lagrange_platform_swap_max_mb` (1/32) and `lagrange_tenants_swap_max_mb` (1/16) to the role defaults; write `MemorySwapMax` from them in `product.slice-20-memory.conf.j2` and `postgresql-memory.conf.j2` (D1); update `molecule/cohost/vars/host.yml`. Verify FR-396/S1 passes; fault-inject by writing `lagrange_swap_max_mb` for the platform cluster, and FR-396/S1 must fail.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/confinement/templates/postgresql-memory.conf.j2 -- the platform cluster's `MemorySwapMax` written from `lagrange_swap_max_mb` instead of `lagrange_platform_swap_max_mb`
  Caught-by: packages/lagrange_host/test/confinement_swap_bounds_test.exs -- "the bounds are written from the host's memory" (left "992M", right "248M"); also "a unit over its new bound keeps running: the drop-in only reloads systemd"
- [x] 2.2 In `swap_and_oom.yml`, refuse in `--check` when the four bounds sum past the swap file's size, naming each and the size (D2). Read the `MemorySwapMax` of other products' slices on the host into the sum (D2). Verify FR-396/S2, FR-396/S4 and FR-017/S5 pass; fault-inject by dropping the sandbox slice from the sum, and FR-396/S2 must fail; fault-inject by leaving out the other products' slices, and FR-396/S4 must fail.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/confinement/tasks/swap_bounds.yml -- the `-sandbox.slice` entry removed from `lagrange_swap_bounds`
  Caught-by: packages/lagrange_host/test/confinement_swap_bounds_test.exs -- "bounds larger than the swap are refused, naming the four and the swap, before any unit" (the play passed at 1024 MB); also "a co-hosted product's bound counts toward the sum"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/confinement/tasks/swap_bounds.yml -- `+ lagrange_other_swap_bounds.stdout_lines` removed from `lagrange_swap_bounds`
  Caught-by: packages/lagrange_host/test/confinement_swap_bounds_test.exs -- "a co-hosted product's bound counts toward the sum" (the play passed at 2048 MB)
  Result: the refusal lives in `tasks/swap_bounds.yml`, imported by `swap_and_oom.yml` after the FR-017/S8 check and by `host.yml` ahead of the machine's drop-ins, so the host play refuses before it writes the clusters' drop-ins. The host's swap is `SwapTotal` from `lagrange_proc_meminfo`, or `lagrange_swap_size_mb` while no swap is active. Other products' slices come from `systemctl show '*.slice'`, leaving out this product's own slices and the root, system, user and machine slices. FR-017/S5 (the floors, `databases/tasks/preflight.yml`) is unchanged; lagrange_host holds no test tagged with it, and `check_verdict_test.exs` now also holds the new refusal to `ignore_errors: false`.
- [ ] 2.3 A lowered bound reloads systemd and restarts no unit. Verify FR-396/S3 passes, and in the confinement Molecule scenario `memory.swap.max` reads the new bound with the cluster's `ExecMainStartTimestamp` unchanged; fault-inject by notifying the cluster's restart handler, and FR-396/S3 must fail.

## 3. Close

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.check`, `openspec validate keep-the-platform-out-of-swap --strict` and `mix gatehouse.handback`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}

## 4. After the next converge

- [ ] 4.1 {person: person/001-after-the-production-converge-read-the-host.md} After Axonn's production host converges with this change, read for 24 hours `/proc/pressure/memory`, swap per holder (`memory.swap.current`) and oomd kills, and write them with `MEASURED <date>` into design.md, Risks, beside the 2026-11-14 numbers. {no-behavior: a reading on the production host; the logic is graded by 1.1 to 2.3} {tier: standard}
