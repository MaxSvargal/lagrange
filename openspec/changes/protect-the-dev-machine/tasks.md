## 1. Disk floor (ship now)

- [x] 1.1 Add `Gatehouse.HeavyRun.DockerDisk.free_bytes/0` and call it from `hold/2` after the port is held, with the floor from `.gatehouse.exs`; verify `testing/FR-945/S1`–`S4` with an injected probe; oracle: on `main` S1 runs the first step.
- [ ] 1.2 Pin the `df` parse against output captured from Docker Desktop and a Linux host; verify the parse test.
  Open: the Docker Desktop captures (busybox and GNU `df -Pk /`) are in `packages/gatehouse/test/fixtures/docker_df/`; a Linux-host capture needs the host.

- [x] 1.3 Wrap the fixture path of `mix host.rehearse` in `Gatehouse.HeavyRun.turn/2` behind `Code.ensure_loaded?/1`; verify `testing/FR-1008/S1` and `S2` with `GATEHOUSE_HEAVY_PORT` set and a stub release script; oracle: on `main` S1's stub build runs while the lock is held.

## 2. Skips keyed by code

- [x] 2.1 Read sobelow's JSON findings in `Gatehouse.Sobelow` and match them against `.sobelow-skips.tsv`; verify `testing/FR-946/S1`–`S4` over a fixture project; oracle: on `main` S1 fails after the inserted lines.
- [x] 2.2 Add `mix gatehouse.sobelow.migrate`, migrate Lagrange's 13 rows with reasons, and fail a non-empty `.sobelow-skips`; verify `testing/FR-946/S5` and `mix precommit`'s sobelow step on the migrated tree.

## 3. A checkout's own deps (ship now)

- [x] 3.1 Add the `deps_own` step first in precommit, reading `deps`'s resolved path and each dependency's status against the lock; verify `testing/FR-1024/S1` and `S2` in a scratch checkout; oracle: on the current code S1's precommit starts its steps.
  Verify: `ops/test/gates/deps_own_test.exs` (`testing/FR-1024/S1`, `S2`) over a scratch checkout run through the precommit list; the hook's auto-run passed S2 and the passing case, S1 was written and not rerun in this lane.
  Fault-injection: drop the `needs: ["deps_own"]` map in `Ops.Gates.list(:precommit)`; S1's `refute_received {:ran, _}` fails as the other steps start.
  Caught-by: `ops/test/gates/deps_own_test.exs` S1.
- [x] 3.2 Add `mix gatehouse.worktree add PATH BRANCH`, cloning `deps` and `_build` with `cp -Rc` on APFS and a plain copy elsewhere, then `mix deps.get` in the new worktree; verify `testing/FR-1024/S3`; oracle: the main checkout's `deps` mtimes and versions are unchanged after the command.
  Verify: `packages/gatehouse/test/mix/tasks/gatehouse_worktree_test.exs` (`testing/FR-1024/S3`) with a fake `mix` on PATH that writes the lock's ash_sql into `deps`; written and not run in this lane.
  Fault-injection: link `deps` from the main checkout in place of the clone; S3's main-checkout version and mtime assertions fail as `deps.get` rewrites it.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_worktree_test.exs` S3.
- [x] 3.3 Point `docs/agents/testing-runs.md`'s worktree note at the command.
  Verify: the note names `mix gatehouse.worktree add PATH BRANCH` and `deps_own`; doc-only, no behaviour.

## 4. Consumers

- [ ] 4.1 Hand Axonn the migration of `apps/axonn/.sobelow-skips` and `SOBELOW-SKIPS.md` as a change in Axonn's tree; verify Axonn's sobelow step after its pin bump.
  Open: Axonn's own tree; once its Lagrange pin takes this change, it runs `mix gatehouse.sobelow.migrate` there.

## 5. Later

- [ ] 5.1 A memory floor and reading a step's exit 137 as out of memory, under a follow-up change once the disk floor has run for a week.
