## 1. Disk floor (ship now)

- [x] 1.1 Add `Gatehouse.HeavyRun.DockerDisk.free_bytes/0` and call it from `hold/2` after the port is held, with the floor from `.gatehouse.exs`; verify `testing/FR-945/S1`–`S4` with an injected probe; oracle: on `main` S1 runs the first step.
- [ ] 1.2 Pin the `df` parse against output captured from Docker Desktop and a Linux host; verify the parse test.
  Open: the Docker Desktop captures (busybox and GNU `df -Pk /`) are in `packages/gatehouse/test/fixtures/docker_df/`; a Linux-host capture needs the host.

- [x] 1.3 Wrap the fixture path of `mix host.rehearse` in `Gatehouse.HeavyRun.turn/2` behind `Code.ensure_loaded?/1`; verify `testing/FR-1008/S1` and `S2` with `GATEHOUSE_HEAVY_PORT` set and a stub release script; oracle: on `main` S1's stub build runs while the lock is held.

## 2. Skips keyed by code

- [x] 2.1 Read sobelow's JSON findings in `Gatehouse.Sobelow` and match them against `.sobelow-skips.tsv`; verify `testing/FR-946/S1`–`S4` over a fixture project; oracle: on `main` S1 fails after the inserted lines.
- [x] 2.2 Add `mix gatehouse.sobelow.migrate`, migrate Lagrange's 13 rows with reasons, and fail a non-empty `.sobelow-skips`; verify `testing/FR-946/S5` and `mix precommit`'s sobelow step on the migrated tree.

## 3. Consumers

- [ ] 3.1 Hand Axonn the migration of `apps/axonn/.sobelow-skips` and `SOBELOW-SKIPS.md` as a change in Axonn's tree; verify Axonn's sobelow step after its pin bump.
  Open: Axonn's own tree; once its Lagrange pin takes this change, it runs `mix gatehouse.sobelow.migrate` there.

## 4. Later

- [ ] 4.1 A memory floor and reading a step's exit 137 as out of memory, under a follow-up change once the disk floor has run for a week.
