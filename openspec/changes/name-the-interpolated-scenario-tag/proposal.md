# Name the interpolated scenario tag

## Why

A test in `packages/lagrange_host/test/loop_host_mix_test.exs` ("a connection that ends") builds its scenario tag by interpolation inside a `for`. The link check reads the source and does not evaluate it, so the archive of 2026-12-31 said only that the scenario "has no test keyed by it" while the test stood in the tree. The reader had to find the cause by hand.

## What Changes

- The finding for an unlinked scenario names the interpolated tag whose literal beginning the id has, with its file and line, and says to write the full id as a literal.

## Non-Goals

- The scanner evaluates no code: an interpolated tag still links nothing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-12288`.

## Impact

- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex`. The archive prints the same finding.

## Metric

| Item | Baseline (2026-12-31) | Target |
|---|---|---|
| Unlinked findings that hide an interpolated tag | 1 | 0 |
