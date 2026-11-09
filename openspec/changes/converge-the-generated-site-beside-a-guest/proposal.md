## Why

On 2026-11-08 and 2026-11-09 staging, an owner (Axonn) naming a guest, needed seven converges before one ran clean. Each failure came from the generated `site.yml`, not from a role run alone: `media_programs` registered `lagrange_ffprobe` in the host play, which shadowed the path default in the tenant play, so the read-back failed; `lagrange_host_owner` was read without a default in a play that had none; the old-name tasks flip-flopped units between converges. The `cohost` scenario hand-writes the owner's play "in the generated site's order", so it never ran the plays a product actually converges, and no scenario converges a generated site twice.

## What Changes

- **A Docker scenario converges a generated site for an owner that names a guest.** The test writes a fixture product whose `ops/host.exs` names a guest, generates its `site.yml` with `LagrangeHost.Playbook`, and converges it, host play and tenant play together, as `mix host.converge` would.
- **A second converge changes nothing.** The scenario's idempotence step runs the same site again and fails on any `changed`.
- **The drift check finds nothing after it.** The verify step runs the drift summarizer in check mode against the same tree and fails on any finding.
- Roles that need a built release (tag `runtime`) are skipped; the scenario grades the converge, not a deploy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: a generated site with an owner and a guest converges, converges again to no change, and leaves no drift.

## Impact

- `lagrange_host`: a fixture product under `test/fixtures/site_cohost`, a test that generates and converges it through `LagrangeHost.Molecule.run/3`, tagged `:integration_docker`.
- No role changes; failures it finds are fixed in the role that fails.

## Non-Goals

- Replacing the `cohost` scenario, which grades the guest's cutover and the owner's probe through Caddy.
- A deploy in the container.

## Assumptions

- The Molecule host image already carries what the host and tenant plays install; a missing package is added to `packages.list`, as the image check demands.

## Consumers

- Axonn and Reelsberry converge generated sites; staging is an owner (Axonn) with a guest declared.
