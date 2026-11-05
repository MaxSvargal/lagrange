## Why

The host gets dirty in ways no step notices until someone reads the logs. `site.back:` alerts fired and stayed firing until `OutageNotice.settle/1` was added by hand. A latin1 warning printed on every sandbox launch because `env -i` cleared `LANG`, and `mix host.deploy` reported green. Reconciliation destroyed browser sandboxes it listed and no record claimed, until `BrowserSandbox.provision/4` set `listed: false`. A stage lease renew logs "Unknown Error ... no errors were produced due to return_errors? being set to false", which names no cause. Run events and stage manifests carrying a NUL byte are dropped by Postgres with `22P05`. A transcript read that landed after its run moved left Axonn's composer addressing a finished role, and the next message was refused as "addressee gone", because the events the catch-up read found never reached the host's `handle_feed/2`; Axonn re-reads the run in `tracked/1` to cope. Each was fixed once, in one place; this change makes each class impossible to reintroduce.

## What Changes

- **An alert declares how it resolves.** Firing takes `resolves: :condition` (the firing code resolves it) or `:notice` (the platform resolves it once its notification has gone out). A gate fails a fire that declares neither. `OutageNotice.settle/1` becomes the platform's notice sweep.
- **A deploy reads its own logs.** After a good cutover, `mix host.deploy` reads the journal of the product's and the platform's units over a settle window and exits 3 on any error or warning line, unless an accepted-log row with a reason names it.
- **A deploy reads its sandboxes and alerts.** At the end of the same window, `mix host.deploy` exits 3 when a sandbox record is `failed` by a host cause, when one is `starting` past the start's hold, or when an operator alert is open. On 2026-11-04 and 11-05 the operator ran these checks after each deploy as ad hoc ssh and psql queries.
- **Reconciliation destroys only what hosting provisioned.** A sandbox another platform part starts is unlisted, a gate fails a sandbox built outside hosting's provisioning without `listed: false`, and two products on one host never reconcile each other's sandboxes.
- **A bulk write's failure names its cause.** Platform bulk operations ask for their errors, and a gate fails one that does not.
- **NUL bytes no longer drop a row.** Run events and stage manifests replace NUL with U+FFFD at every depth before they are stored.
- **A host hears about every event the shell draws.** When the shell starts following a run, the events its catch-up read finds go to the host's `handle_feed/2` once, as live deliveries already do.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: how an alert resolves.
- `deployment`: what `mix host.deploy` checks after a cutover: the journal, the sandbox records and the open alerts.
- `hosting`: which sandboxes reconciliation may destroy.
- `engine`: bulk write errors, and NUL bytes in run events and stage manifests.
- `web-shell`: what the hosting view is handed when the shell starts following a run.

## Impact

- `lagrange_observability`: `Lagrange.Observability.Alert` gains `resolves`; a notice sweep worker.
- `lagrange_hosting`: `OutageNotice`, `StrandedSandboxes` (callers of `fire_alert!`), `Reconcile`.
- `lagrange_host`: `mix host.deploy`, `LagrangeHost.Logs`.
- `lagrange_browser`: `BrowserSandbox` (already unlisted; covered by the new rule).
- `lagrange_engine`: `StageLease.bulk_records/3`, the RunEvent `:emit` and stage `:record_manifest` actions.
- `lagrange_web_kit`: `LagrangeWeb.Shell.Live.RunFeed.start/3`, which leaves for Axonn's repository with the chat studio (`split-the-core-from-the-agent-studio`). The fix lands here first and moves with the file (design D7).
- If `lagrange_hosting` leaves at its decision point (`split-the-core-from-the-agent-studio` D7), the tasks still open on it move with it (design D8).
- `ops/lib/gates/source_rules/`: three rules (alert resolution, unlisted sandboxes, bulk errors).
- Products: any `fire_alert!` call or `%ExSandbox.Sandbox{}` literal in a product fails the new rules until it declares.

## Non-Goals

- Reading traces after a deploy. The journal comes first; traces are a later task once a host trace store is named.
- Changing ex_sandbox's `listed` default. That is FoundryStack/ex_sandbox's change; the platform states it at its own boundary.
- Rewording any existing alert rule or warning text.
- Keeping NUL bytes byte for byte. A transcript reader sees U+FFFD.

## Assumptions

- The settle window is two minutes from cutover, configurable per product.
- A sandbox's owner stamp (`config :ex_sandbox, :docker, owner:`) is per product, as `Lagrange.Hosting.Extension` sets it today.
- A warning a product cannot fix yet is accepted by a row with a reason, not by a broader filter.

## Consumers

- Axonn: `packages/lagrange_hosting/lib/lagrange/hosting/outage_notice.ex` fires and resolves its own notices today, and Axonn's host runs the deploy and reconciliation this changes.
- Axonn: its `tracked/1` re-read of the run (Axonn 897448d92) can go once its pin carries `web-shell/FR-412`.
- Reelsberry: joins the same host and takes every rule through its pin, and hosts the same transcript pane.

Cost: one attribute and one sweep worker in observability, a log read and one release query in `host.deploy`, three source rules, one Ash change shared by two actions, one `handle_feed/2` call in `RunFeed.start/3`.
Escape hatch: an accepted-log row per known line; `listed: false` stated at the call site; `return_errors?: true` is the only form the bulk rule accepts.
