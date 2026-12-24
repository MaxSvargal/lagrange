## 1. Host

- [ ] 1.1 Write `deployment/FR-241/S3` first in `packages/lagrange_host/test/host_loop_slice_test.exs` over fixture rows; red with no `loop:` block. Then add the block to the tenant row, the loop slice to the `confinement` role, the loop service's `Slice=`, and the loop slices to the memory preflight by design D1. Verify S3 and the existing confinement tests. Fault-injection plan: leave loop slices out of the sum; S3 converges. Oracle: summing `memory_high` instead of `memory_max` passes S3's refusal and fails its named figures.
- [ ] 1.2 Write `deployment/FR-241/S1` and `S2` first as host scenarios on the container host the package's host tests use; red with no slice. Verify S1 and S2 by `cpu.stat`. Fault-injection plan: drop `Slice=` from the service; S2 uses every core. Oracle: a slice with `CPUWeight` only passes S1 and fails S2.
- [ ] 1.3 Write `deployment/FR-242/S1`, `S3` and `S4` first as host scenarios on an XFS loop device made with `reflink=1` and mounted with `pquota`, and an ext4 loop device; red with no quota. Then add the host profile value `loop_worktree_fs:`, the project quota to the `storage` role and the mount check by design D2. Verify S1, S3 and S4. Fault-injection plan: set a soft limit only; S1's write succeeds. Oracle: a quota on the tenant's home instead of its worktree directory passes S3 and fails S1.
- [ ] 1.4 Write `deployment/FR-243/S1` to `S4` first as host scenarios; red with no test cluster. Then add the `test_database` role with each role's connection limit and the cluster's `max_connections`, the per-tenant heavy port in the allocation, the service environment and the drift check by design D3 and D4. Verify S1 to S4. Fault-injection plan: grant `CONNECT` to `PUBLIC`; S2 connects. Oracle: one shared heavy port passes S2 and S3 and fails S1.

## 2. Test kit and sizing

- [ ] 2.1 Write `testing/FR-1104/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/database_named_server_test.exs` against a server started without Docker's network alias; red while the named path migrates. Then build and clone templates on a named server, named with the role. Verify S1 to S3 and the existing database tests. Fault-injection plan: drop the role from the template name; S3 shares one. Oracle: cloning without checking `CREATEDB` passes S1 and S3 and fails S2. {tier: standard}
- [ ] 2.2 Write `testing/FR-1105/S1` and `S2` first in `packages/gatehouse/test/gatehouse/machine_limits_test.exs` over a fixture cgroup tree; red with no cgroup read. Then read `cpu.max` and `memory.max` along the path in the load sizing. Verify S1, S2 and the existing sizing tests. Fault-injection plan: read only the leaf cgroup; a fixture with the limit on the parent fails S1. Oracle: rounding cores up passes S2 and fails S1 with `350000 100000` in its companion case. {tier: standard}

## 3. Loop worktrees

- [ ] 3.1 Write `coding-loop/FR-176/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/worktree_seed_test.exs` with a fixture repository and a stubbed `mix`; red while `create/5` prepares cold. Then seed by design D5 with `Gatehouse.Handback`'s clone, refresh the base on a stamp mismatch, and set `HEX_HOME` and `MIX_HOME`. Verify S1 to S3 and `worktree_test.exs`. Fault-injection plan: skip the stamp check; S2's worktree carries the old lock's deps. Oracle: seeding after `deps.get` passes S2 and fails S1's nothing-fetched assertion. {tier: standard}
- [ ] 3.2 Write `coding-loop/FR-177/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/retention_test.exs` with a fixed clock; red with no retention. Then add `loop: [retention:]`, the shedding of design D6, the watch's `gc` per base commit, the `disk` hold and its person item. Verify S1 to S4. Fault-injection plan: order by size instead of age; S3 removes the wrong run. Oracle: removing the whole worktree passes S1's bytes assertion and fails S2. {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate budget-each-loops-machine-share --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}

## 5. Host measurement

- [ ] 5.1 {person: person/001-on-the-team-host-after-1.md} On the team host, after 1.1 to 3.2, cut three loop worktrees for one tenant cold and three seeded, and record the wall time, `du` and quota usage of each as `MEASURED` in the design. Verify the seeded median is below the cold median. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 3.2}
