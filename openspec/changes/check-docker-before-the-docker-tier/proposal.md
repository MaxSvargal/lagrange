## Why

Docker Desktop's VM disk went read-only on the dev machine. `docker
info` kept answering 0, so the `:integration_docker` tier's probe in
`packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs` said the
tier was on, `Ops.Lanes.due_tiers/0` started the Docker lanes
(`packages/lagrange_host`, `packages/lagrange_browser` and `ops`), and
every container start failed inside the tests as a code failure.

`keep-lanes-from-filling-the-disk` (approved) adds the `environment`
status, exit 75 and a `docker` kind. Its `testing/FR-1059` confirms the
docker kind after the step only by a failing `docker info`, and the
read-only kind only by a write probe on the host's `_build` and temp
directory. A read-only VM passes both, so the step stays `failed`, and
nothing checks the Docker VM before the tier starts.

MEASURED 2026-11-06 on the dev machine (Docker 29.8.2, overlayfs, 14
cores, 1-minute load about 60): `docker info` 145 to 171 ms; `docker
volume create` plus `docker volume rm` 67 ms; `docker run --rm
--network none --entrypoint true postgres:18-alpine` 18.9 s on a cold
image and 217 to 263 ms once cached.

## What Changes

- Before it starts any due `:integration_docker` lane, the gate checks
  the Docker VM: `docker info` answers 0 within 10 s, and a volume
  create and remove succeeds, which writes the VM's disk.
- A failed check ends the run `environment` with the kind `docker`, the
  check that failed and its output's first line, and exit 75, as
  `testing/FR-1059` defines for a step; no Docker lane starts.
- The same write probe counts as confirmation of the `docker` kind
  after a step whose output holds `Read-only file system` and names
  Docker.
- Docker not installed keeps today's line, "not run, its probe answers
  no on this machine".

## Non-Goals

- Repairing the VM. The fix line names Docker Desktop's restart and its
  disk reset; the gate does neither.
- The disk floor. `keep-lanes-from-filling-the-disk` owns free space.
- Pulling images. The probe uses no image, so a cold machine pays 67 ms,
  not 18.9 s.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1076`.

## Impact

- `gatehouse`: a Docker health check beside the disk and environment
  checks of `keep-lanes-from-filling-the-disk`.
- `lagrange_ops`: `Ops.Lanes.due_tiers/0` runs the check before the
  Docker lanes.

## Consumers

- Axonn: its `.gatehouse.exs` shares the `:integration_docker` tag,
  so a broken Docker VM ends its gate with exit 75 and the fix line
  instead of a page of container failures.
  Cost: none in code; 67 ms per gate run with a due Docker lane.
- Reelsberry, RESHER: the same through their pin.
  Cost: as for Axonn.
  Escape hatch: none needed; the check runs only when Docker is
  installed and a Docker lane is due, and its fix is a restart.
