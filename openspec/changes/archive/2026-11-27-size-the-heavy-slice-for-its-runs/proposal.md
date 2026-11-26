## Why

The `loop_host` role sizes `heavy.slice` with the prepush ceilings: 14G high
and 18G max, the `lagrange_loop_heavy_memory_*` defaults in
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:147-148`. The heavy-run queue admits
`lagrange_loop_heavy_runs` runs into that one slice, two by default. Two
product proofs need more than 14G together, so the slice throttles them at
`MemoryHigh`. The throttle raises memory pressure on the user manager, and
systemd-oomd kills whatever holds the pressure under `user@1000.service`,
including the rootless Docker scope that holds the test databases of every
run on the host.

## Evidence

- 2026-11-23 10:02:34, host 217 (16 CPUs, 31 GB): systemd-oomd killed
  processes in both running heavy units
  (`gatehouse-heavy-1795426899653303-c250`, `-1795427047723671-cdd9`) and
  114 processes in the rootless `docker-631bbc...scope`. The Axonn hotfix
  proof ended with exit 75, a lost heavy run, and had to start again.
- `heavy.slice` `MemoryPeak` was 15.04 GB before the kill. With the ceilings
  raised at runtime to 20G/24G (`systemctl --user set-property --runtime`),
  the next two side-by-side proofs peaked at 18.4 GB, above the old 18G
  `MemoryMax`.
- `user@1000.service` carries `ManagedOOMMemoryPressure=kill` with a 50%
  limit, so 20 s of throttle in one slice is enough to kill a sibling.

## What Changes

- The `heavy.slice` ceilings default to a share of physical memory sized for
  `lagrange_loop_heavy_runs` runs, not to the prepush slice's fixed bytes.
- The rootless Docker service of a loop account is the last unit oomd picks
  under the user manager, so a throttled proof does not take the test
  databases of other runs with it.

## Non-Goals

- No change to the prepush, `app.slice` or `lagrange-runs.slice` ceilings.
- No change to how many heavy runs a host admits.

## Capabilities

### New Capabilities

- `deployment/FR-1493`: the heavy slice holds the heavy runs the host admits.

### Modified Capabilities

None.

## Impact

`packages/lagrange_host/priv/ansible/roles/loop_host` (defaults, the
`heavy.slice` template, the rootless Docker unit drop-in) and its converge
tests. Hosts take it on the next `mix host.converge --host loop`.

## Metric

No systemd-oomd kill under a loop account's user manager on host 217 over
a week of gate traffic. There was one on 2026-11-23.
