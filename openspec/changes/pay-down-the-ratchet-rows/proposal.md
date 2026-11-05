## Why

The lanes of 2026-11-05 left four ratchets over their rows or full of
debt nobody pays. Each was checked against `main` on 2026-11-05:

- **Compile-connected edges over their rows** (report-only,
  `ops/baselines/compile_connected.tsv`, `platform/FR-064`):
  `lagrange_kernel` 45 > 38 (`ActorPersister -> User`, five resources
  `-> Checks.ProductAllows`, `Outbox -> Outbox.SignalReceipt`);
  `lagrange_web_kit` 49 > 38 (seven plugs and auth modules
  `-> Shell.Router`, `ExportController` and `ExportHTML -> LagrangeWeb`);
  `lagrange_engine` 106 > 99 (six modules `-> RoleOptions`,
  `Flow.Dsl.Extension -> ProcessDefaults`); `lagrange_gen` 1 > 0
  (`Accounts.Igniter -> Plan`). Each edge recompiles its dependents on
  every edit, and a report nobody acts on stops being read.
- **Agent docs over their byte rows** (`docs/agents/bytes.ceiling`,
  `mix docs.rules`): `codemap.md` 5276 > 5170, `conventions.md`
  16089 > 15533, `gates.md` 15546 > 14767, `testing-fixtures.md`
  8830 > 8446, `testing-practices.md` 5708 > 5607, `testing.md`
  7766 > 7436, `testing-evidence.md` 9303 > 9298, `testing-tiers.md`
  3551 > 3548. Every agent session loads these docs. The lane's claim
  that many `openspec/specs/*/spec.md` were over their ceilings is
  false: `mix gatehouse.openspec.bytes` finds every spec within its row
  on `main`.
- **`--write` erases the headroom `--reset` gave.** `--reset` rounds
  each row up to the next 1000 bytes, but `--write` lowers rows to the
  exact size
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex:68-87`,
  as `verification/FR-071` says today). The next one-line edit to a
  spec is then a finding.
- **1,213 cited requirement ids are held by no spec**
  (`mix gatehouse.openspec.cited`, `ops/baselines/cited_ids.tsv`):
  agents 703, sandbox 119, routing 107, studio 96, deployment 41,
  x 22, orders 21, design 20, shop 9, api 8, assets 7, nrouting 4,
  agents-runs, kernel, tbilling, testing and verification 3 each,
  nbilling and platform 2 each, cap, ghost, nshop and studio-design 1
  each. Example: `flow/signals.ex` cites `agents/FR-465`. A reader who
  follows such an id finds nothing. Some namespaces (`x`, `cap`,
  `ghost`, the `n*` and `t*` ones) are test fixtures counted as debt.
  `orders` was raised for fixture ids (commit 26028c13).
  `give-every-ratchet-an-owner-and-an-end` gives each row an owner and
  an end. It does not pay the rows down.

This change comes after `give-every-ratchet-an-owner-and-an-end`, which
changes the rows' format that this change lowers.

## What Changes

- **`--write` lowers a spec's row to the size `--reset` would write.**
  The 1000-byte headroom survives.
- **Fixture ids get a namespace the count skips.** It is `fixture-*`,
  and it is valid only under `test/`.
- **The cited-ids rows are paid down by namespace.** Each id is
  adopted into a spec, re-cited to the id that holds the behaviour, or
  dropped.
- **The compile-connected edges and the doc bytes go back under their
  rows.** An edge that must stay is recorded with its reason.

## Non-Goals

- Making any of these ratchets blocking. Their blocking status is
  `give-every-ratchet-an-owner-and-an-end`'s decision.
- Raising a row to make a report go away without a stated reason.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: modifies `verification/FR-071`; adds
  `verification/FR-1030`.

## Impact

- `packages/gatehouse_openspec`: `SpecBytes.write/1` and the cited-ids
  count.
- `packages/lagrange_kernel`, `lagrange_web_kit`, `lagrange_engine`,
  `lagrange_gen`: compile-time references turned into runtime ones.
- `docs/agents/*.md`: trimmed or split.
- Source files across packages: citations re-pointed or dropped.

## Consumers

- RESHER, axonn, Reelsberry: `--write` keeps more headroom in their
  spec rows too. Cost: none. Escape hatch: `--reset`.
