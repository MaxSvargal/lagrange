## Context

The `:integration_docker` tier is "probed: `docker info` answers 0"
(`packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs`).
`Ops.Lanes.due_tiers/0` prints a "not run" line for each tier whose
probe answers no, and starts the due lanes of the others; `ops/tiers.exs`
names the Docker lanes in `packages/lagrange_host`,
`packages/lagrange_browser` and `ops`.

`keep-lanes-from-filling-the-disk` defines the `environment` outcome
(`testing/FR-1057` to `FR-1061`): a step whose output holds a known
signature ends `environment` when a probe confirms the cause, the run
exits 75, writes no verdict and no catch row, and the loop ends the
task `waiting`. Its docker kind is confirmed by a failing `docker info`;
its read-only kind by a write probe in `_build` and the temp directory.

When Docker Desktop's VM disk turns read-only the daemon still answers
`docker info`, and the host's directories are writable, so neither
probe confirms; the Docker lanes run and fail as code.

## Measurements

MEASURED 2026-11-06, Docker 29.8.2 on overlayfs, 14 cores, 1-minute load
about 60, each over 3 or 4 runs:

| Command | Wall |
|---|---|
| `docker info` | 145 to 171 ms |
| `docker volume create` then `docker volume rm` | 67 ms |
| `docker run --rm --network none --entrypoint true postgres:18-alpine`, cold image | 18.9 s |
| the same, cached | 217 to 263 ms |

## Decisions

### D1. A volume, not a container, probes the VM's disk

Creating a named volume makes a directory under the daemon's data root
on the VM's disk; on a read-only disk it fails. It needs no image, so it
costs 67 ms on any machine, against 18.9 s for a container on a cold
one. The probe names its volume `gatehouse-probe-<os pid>` and removes
it; a leftover from a killed run is removed by name prefix on the next
probe.

### D2. Check once, before the first Docker lane

`due_tiers/0` runs the check when Docker is installed and at least one
`:integration_docker` lane is due. `docker info` gets 10 s (60 times its
measured wall, for a VM that is waking); the volume probe 10 s. A
failure prints the `environment:` line with kind `docker`, the failed
command and its first output line, and the fix "restart Docker Desktop;
if the disk stays read-only, reset its disk image", then the run ends
75 with no Docker lane started. Non-Docker lanes of the same run still
run and report, as `testing/FR-1059` does for other steps.

### D3. The same probe confirms after the fact

A step whose output holds `Read-only file system` together with a
Docker signature (`docker:`, `Error response from daemon`) is confirmed
as kind `docker` when D1's probe fails at the step's end, beside
`testing/FR-1059`'s `docker info` check.

## Reuse record

- The `environment` line, status, exit 75 and kinds come from
  `keep-lanes-from-filling-the-disk`; this change adds one check and one
  confirmation, no new outcome.
- The tier table's probe stays the "installed and answering" test; the
  health check runs only for tiers the probe turned on.

## Enforcement

`testing/FR-1062` scenarios in
`packages/gatehouse/test/gatehouse/docker_health_test.exs`, through a
`docker` executable seam (a script on `PATH` that answers per argument),
run by `package_tests`. No test needs a real Docker.

## Risks

- A daemon that refuses volume creation for another reason (a policy
  plugin) would read as a broken VM. The line names the command and its
  output, so the person sees which.

## Open Questions

None.
