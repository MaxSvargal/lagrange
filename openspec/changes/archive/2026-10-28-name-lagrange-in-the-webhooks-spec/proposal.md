## Why

The webhooks spec's purpose says its structure lives in `Axonn.Webhooks`
and is derived by `mix openspec.ash.sync`. The domain is
`Lagrange.Webhooks`, and the spec has no derived region. The split's
rename of `webhooks/FR-004` also left the spec 3 bytes over its row in
`openspec/specs/bytes.ceiling`.

## What Changes

- The purpose names `Lagrange.Webhooks` and drops the derived-region claim.

## Non-Goals

- Raising the bytes ceiling.
- The other specs that still name `Axonn` modules.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `webhooks`: the purpose only; no requirement changes.

## Impact

`openspec/specs/webhooks/spec.md`.
