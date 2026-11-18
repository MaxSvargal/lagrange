> Superseded in part 2026-11-18 by `declare-gatehouse-settings-in-one-schema`: the environment reads of task 2.2 become rows of the settings schema; the open defect fixes still run.

## Why

The ratchet lanes (`pay-down-the-ratchet-rows`, lane rp-ratchet-rows) and
the surface lanes (`declare-the-public-surface-in-one-place` and
`version-the-public-surface`, lanes rp-surface3 and rp-flows2) left
follow-ups that no change owns (debt register items 75 to 78 and 85 to
90). Checked on `main` at ebcf892d, 2026-11-05:

- **Eight DSL-forced compile edges carry an end date they can never
  meet** (item 75). `pay-down-the-ratchet-rows` D9 kept them with
  `until: 2027-01-27`, because an Ash `policies` check or a domain's
  `resources` section is a compile-time reference. On that date the debt
  check (`testing/FR-929`) fails rows no code change in the package can
  pay.
- **`mix gatehouse.openspec.cited --write` can raise a row** (item 78).
  `Gatehouse.OpenSpec.CitedIds.write/1` writes today's counts as they
  are, so a lane that cites an unheld id and runs `--write` hides the
  rise that `testing/FR-298` exists to catch.
- **`testing/FR-086` is cited and held by no spec** (item 76, the
  `testing` row of `pay-down-the-ratchet-rows` D8). `LagrangeTestKit.Bucket`
  implements it; the text lives only in Axonn's history.
- **`on_bound` is missing from `lagrange_engine`'s `surface.baseline`,
  and its options row reads 102 against 103 options** (item 85). The
  option came with `park-a-flow-on-a-spent-bound`, and the baseline was
  not rewritten in that commit.
- **Env reads are over their rows** (item 89) in `source_cache`,
  `lagrange_hosting` (4 against 2), the Stripe adapter (2 against 1),
  pubsub, `lagrange.signals` and the web kit's router data row
  (`platform/FR-042`).
- **The upgrade dry run misses aliased names, and the snapshot misses
  events an `events/0` gets from another function** (item 90).
  `version-the-public-surface` matches product files by full name
  (`platform/FR-100`), so `alias Lagrange.Engine.Flow` followed by
  `Flow.run/2` is not listed; and an `events/0` that returns another
  module's list adds no `event` rows (`platform/FR-099`).

## What Changes

- **A debt row may name the DSL section that forces its edge instead of
  an end date**, and the debt check verifies the section still names the
  target (`testing/FR-1049`). The eight rows of D9 move to it.
- **`--write` never raises or adds a cited-ids row** (`testing/FR-298`
  modified).
- **`testing/FR-086` is adopted** under its cited id; the `testing` row
  of `ops/baselines/cited_ids.tsv` falls from 2 to 0.
- **The engine surface baseline and options row are made true**, the
  env reads are moved into each package's Config module, and the dry run
  and the event reader are completed against their existing platform
  requirements.

## Non-Goals

- Adopting the 692 `agents` citations, the `deployment`, `assets`,
  `api` and `design` rows, or drafting `agents/FR-277`, `FR-250`,
  `FR-272` and the partial matches (items 76 and 77): those are
  requirements in other capabilities, handed to their owners.
- The ~80 product rows that are dead because products call untagged
  modules (item 88): `declare-the-public-surface-in-one-place` task 3.2
  tags them (debt item 32).
- The ~1,190 `unused` lines printed on every surface run (item 88):
  `testing/FR-1062` (`run-fewer-quieter-gates-within-a-budget`) prints an
  unchanged warning as a count only.
- The deprecation window reading age from git instead of the
  `Removed after` date (item 90): a `platform/FR-101` text change, handed
  to the platform owner.
- `declare-the-public-surface-in-one-place` tasks 1.1 to 1.4, 3.1, 3.2,
  4.1 and 4.2 (item 87): already open there, each with a `Deferred:`
  note; not duplicated.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1049` and `testing/FR-086`; modifies
  `testing/FR-298`.

## Impact

- `packages/gatehouse`: `Gatehouse.Bookkeeping.Debt` (the `forced:`
  class), `Gatehouse.PackageSurface` event reader, upgrade dry-run
  matcher.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.CitedIds.write/1`.
- `packages/lagrange_test_kit`: a bucket test.
- `packages/lagrange_engine/surface.baseline`, `options.ceiling`.
- The packages whose env reads move: `lagrange_hosting`,
  `lagrange_payments`, `lagrange_kernel`, `lagrange_web_kit` and the
  owners of `source_cache` and `lagrange.signals`.
- `ops/baselines/compile_connected.tsv`, `ops/baselines/cited_ids.tsv`.

## Consumers

- Axonn, Reelsberry, RESHER: a dry run now lists aliased calls, so an
  upgrade shows more of its cost before it runs. Cost: none.
