## Why

Gatehouse ratchets layers, tiers, seams, the public surface, test lines,
role options, spec and doc bytes. Nothing measures how large one module or
one function grows, how long its moduledoc is, how many config keys a
package reads, or which behaviour has one implementation and no double.
Lagrange today: 98 lib modules over 400 lines and 19 over 800; 224 of 8,136
functions over 40 lines; 233 moduledocs over 15 lines (engine 88, web kit
49, platform 48); 59 app env keys and 47 environment variables read under
`packages/*/lib`; 16 behaviours with one implementation in Lagrange, none
in a product, and no test double. A ceiling row that names a file that no
longer exists stays forever: axonn holds 14.

Depends on: none.

## What Changes

- A gatehouse step `complexity` writes one `complexity.ceiling` per package
  with rows `modules_over_400`, `functions_over_40`, `moduledocs_over_15`,
  `config_keys`, `env_vars`, `single_impl_behaviours`.
- It reports, as `reported:` findings that exit 0 (the
  `report-size-ceilings-and-drop-the-raise-count` rule), each row over its
  ceiling, naming the files.
- `--write` only lowers rows.
- A stale row is `fail-the-gate-on-stale-rows`'s, for every bookkeeping
  kind; this step reports measures only.

## Non-Goals

- Fan-in and fan-out. `domain_graph`, `compile_connected` and the layer
  table already bound them.
- A failing gate. These are reported, like every other ceiling since
  2026-10-20.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-299`, complexity is measured per package
  against a ceiling that only falls.

## Impact

One gatehouse step, one ceiling file per package.

## Consumers

- axonn: `adopt-the-complexity-report` writes its baseline and drops its 14
  stale spec ceiling rows.
- Reelsberry: gets the step with its first baseline.

Cost: one step. Escape hatch: the step reports and never fails.
