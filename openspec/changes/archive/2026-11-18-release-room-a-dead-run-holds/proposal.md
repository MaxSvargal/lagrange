## Why

On staging on 2026-11-08 a single site capture failed with `the capture browser could not start: :no_capacity`. The local gateway's 5200 MB held 3828 MB in six active placements from the 2026-11-04 deploy, and nothing was running in `axonn-sandbox.slice`. The capture needs 1536 MB, so it waited 15 minutes and was refused.

The room leaked through three gaps. Boot recovery in the outgoing slot reserved placements for its repairs and stopped a second later. The incoming slot runs `ExSandbox.Mechanism.Gateway`, which `Placements.placed?/1` does not count, so `register_local/0` skipped its `release_all/0` and `release/3` became a no-op. Reconciliation raised on every run (`ExSandbox.Mechanism.Beam.list_running/0` evaluates `nil or false`), so the six records stayed `running` and no path ever released their placements. A placement is only released by the code path that made it, and nothing notices when that path is gone.

## What Changes

- **A sweep releases placements whose holder is gone.** A placement backed by a sandbox record is released once that record is missing or settled. A placement with no record, a browser run's, holds a lease that its holder renews; one whose lease expired is released. The sweep does not depend on which mechanism is configured.
- **The sweep runs on every reconciliation and every platform boot**, including when a mechanism cannot be listed and when no placed mechanism is registered.
- **`release/3` releases whatever placement the sandbox holds**, whichever mechanism the caller names.
- **A run refused for room first sweeps and retries**, and the refusal names what holds the gateway: how many placements, how many MB, since when.
- **The sweep recounts each gateway's reserved memory** from its active placements and logs any drift it corrects.
- **ex_sandbox's `list_running/0` stops raising** on a running sandbox that has no `:stopped` key.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: a placement whose holder is gone gives its room back; a refused run first frees dead holders; a gateway's reserved total equals its live placements.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Beam.Placements` (sweep, lease renewal in the admission holder, retry on refusal, recount), `Placement` (one `:renew` action), `Gateway` (one `:recount` action), `Lagrange.Hosting.Reconcile` (sweep after each run), `Placements.register_local/0` (sweep on every boot).
- `ex_sandbox`: one comparison in `ExSandbox.Mechanism.Beam.list_running/0` and a conformance case; Lagrange's pin moves to the release that carries it.
- No migration. The lease is the placement's `updated_at`.

## Non-Goals

- Which slot runs boot recovery during a blue/green cutover. The sweep makes a repair started by an outgoing slot harmless; choosing a leader is a separate change.
- Admitting by the slice's measured memory instead of reservations.
- Placement accounting for sandboxes the gateway mechanism launches. They take no placement today and still take none.
- The capture tool's error text in Axonn.
- Alerting on drift. The sweep logs it; an alert rule is the host's.

## Assumptions

- A settled record (`stopped`, `failed`, `destroyed`) runs nothing that its placement must keep room for (`AshSandbox.RegistryTemplate.settled_states/0`).
- A browser run lives in one BEAM process tree; its holder renews while the owner lives, so a lease of 90 seconds renewed every 30 outlives scheduling jitter and dies within two minutes of the owner.
- A live record whose sandbox does not run is reconciliation's to settle; the sweep then frees its placement on its next pass.

## Consumers

- Axonn's site capture admits its browser through `Placements.admit/2` (`apps/axonn/lib/axonn/design/capture/tools/capture_pages.ex`, via `LagrangeBrowser.BrowserSandbox`) and gets the sweep and self-healing refusal through its Lagrange pin.
- Reelsberry's sandboxes and browser runs take the same placements through its Lagrange pin.

Cost: one sweep function, two one-line actions, a renew timer in the existing holder.
Escape hatch: `:lease_ttl_ms` set to `:infinity` turns lease expiry off, and a product that admits nothing never holds a run-backed placement.
