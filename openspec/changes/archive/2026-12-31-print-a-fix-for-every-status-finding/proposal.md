# Print a fix for every status finding

## Why

On 2026-12-31 `mix gatehouse.openspec.status --list` ended with a `FunctionClauseError` in `fix_key("change metadata")` while any metadata finding existed: the kind came with `Gatehouse.OpenSpec.Status`, and the list of keys in `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.status.ex` had no entry and no default for it. The person saw a stack trace instead of the finding's fix.

## What Changes

- The kind `change metadata` has its own fix line, and a kind with no line of its own gets a plain default.
- A test walks every kind the status check gives, read from its source.

## Non-Goals

- The findings themselves and the exit code stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-12282`.

## Impact

- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.status.ex`.
- `gatehouse`: two rows of `packages/gatehouse/priv/refusal_fixes.tsv`.

## Metric

| Item | Baseline (2026-12-31) | Target |
|---|---|---|
| Kinds of status finding with no fix line | 1 | 0 |
