## Why

Axonn's staging tenant served "Waking up" for days. Its lock moved
`ash_sql` from 0.7.6 to 0.8.4, and every start since stopped on
`the dependency does not match the requirement ... got "0.7.6"`. The
start merged the prebuilt dependency set into the workspace file by file.
The refresh had deleted `ash_sql`'s compile manifest, so the merge put the
prebuilt manifest, which names the new lock, beside the workspace's old
`ebin`. Mix trusts a manifest that matches the lock, reads the old
version, and refuses to go on without rebuilding.

The sandbox's record read `running` the whole time. The application
exited at every start, the start's hold logged the outcome and nothing
else, and the gateway answered for running compute, so the cold-start
page said "Waking up" to every visitor and no one saw a fault.

## What Changes

- `Schema.prewarm_command/0` copies each prebuilt dependency and each
  prebuilt build directory whole, and only where the workspace has none.
- The same command deletes a build's manifest when it equals the prebuilt
  one while the build's version differs, so a workspace an older start
  already merged rebuilds that dependency.
- `ApplicationLiveness.hold/1` reads whether the application process
  still runs, and settles the record `failed` with `:resource_cap` and
  the end of the application's log when it exited or did not answer by
  the hold's deadline. `RestartApplication` records those two outcomes
  under the same tenant cause instead of `:timeout`.
- `GatewayBackend.sandbox_report/1` answers `state: :failed` for running
  compute whose record settled `failed` for a tenant cause.
- `MaterializedApp.log_tail/2` reads the end of the serving log, and
  `build_state/1` reads through it.
- `MixCommand.command/2` restores the manifests `mix deps.get` deleted
  only when no dependency's `.hex` or git `HEAD` moved, so a parent of a
  dependency fetched under an unchanged lock is rebuilt.
- The cause moves to `:application_failed` once `ash_sandbox` adds it to
  its closed set; until then it is `:resource_cap`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-303` and `sandbox/FR-304`.

## Non-Goals

- No change to how a publish candidate takes the development build
  (`Publish.Phases.from_development`).
- No log text in the gateway's report. The log is the tenant's, and the
  cold-start page is public.
- No stop of the compute of a record settled this way.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/schema.ex` changes one
shell command. `MaterializedApp`'s start and slot scripts and
`Schema.prewarm/2` run it, and none of them change.

`application_liveness.ex`, `gateway_backend.ex`, `materialized_app.ex`
and `workers/restart_application.ex` change. `Lagrange.Hosting.Test.Mechanism`
gains `on_execute/1`, so a test can say what a command in the sandbox
prints.

## Consumers

- Axonn: its tenant sandboxes start through `MaterializedApp`, and the
  staging tenant's workspace heals at its next start. Its cold-start plug
  already renders "Unavailable" for `state: :failed` that is not drift,
  so it needs no change to stop saying "Waking up".
- Reelsberry: the same start path, once it hosts tenants.

Cost: one shell loop per start over the workspace's build manifests,
and one more read in the sandbox per poll of a start's hold.
Escape hatch: deleting a workspace's `_build` forces a full rebuild.
