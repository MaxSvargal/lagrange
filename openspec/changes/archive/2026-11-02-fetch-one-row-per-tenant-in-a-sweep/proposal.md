## Why

`bound-the-platforms-hot-paths` made a sweep's query count flat, but its listing still
loaded every due run across all tenants and took the unique tenants in Elixir. A backlog
of a million due runs builds a million structs per trigger per pass, so an operator sees
memory and pass time grow in exactly the incident a sweep exists to clear. On `:stranded`
each row also cost a read of its attachment, because the read's hook ran.

## What Changes

- **A listing fetches one row per tenant.** `Lagrange.Engine.Tenants.WithWork` asks the
  trigger's own read for its distinct `tenant_id`s.
- **A listing drops the read's `after_action` hooks.** `NoSandboxHeld` stays in each
  tenant's pass, so a tenant may get a pass that finds nothing, and never loses one.

This corrects D5 of `2026-11-02-bound-the-platforms-hot-paths`, whose sentence "The uniq
is taken in Elixir" no longer holds. `docs/agents/codemap.md` says `archive/` is frozen,
so that file stays as written and `design.md` here is the correction.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-548`.

## Non-Goals

- **Not the per-run attachment read in a tenant's pass.** `NoSandboxHeld` still reads one
  attachment per candidate run there, as it did before either change. It needs a batched
  port call, which is a change to `Lagrange.Engine.Workspace` and its implementations.
- **Not a server cost below the due rows.** See D2.

## Impact

`Lagrange.Engine.Tenants.WithWork` and the moduledoc of `NoSandboxHeld`. No migration, no
public API, no change to which runs a sweep acts on.

## Consumers

Every product on the platform runs these sweeps. None needs to change.
