## Why

See design.md, Evidence. The Ash sections of `openspec/specs/*/contract.md` are derived from the
resources by `mix gatehouse.openspec.ash_sync`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_sync.ex`), but the whole file is read-only
(`readonly:`). Every product change that adds or edits Ash resources therefore
stops at landing on a person step ("Ash sections diverge from the resources"):
RESHER changes 81, 92, 175, 19, 21, 28 and 50 sit on it on 2026-12-18.

Owner decision 2026-12-19, the answer «Да, разблокируй» to: "Считать
Ash-разделы contract.md генерируемыми: посадка пересобирает их сама, защита
остаётся на всём остальном в спецификациях". It is this change's approval
(`--by orchestrator`).

## What Changes

- The `readonly` step passes a read-only `contract.md` whose diff touches only
  the region between the `ash-derived` markers when the whole file equals what
  the sync renders from the tree's domains; the step recomputes it and never
  trusts a marker (`verification/FR-9201`). `Gatehouse.OpenSpec.readonly_written/3`
  answers with `Gatehouse.OpenSpec.AshSync.written/3`.
- Every landing route, the loop lander (`Lagrange.Loop.Land`),
  `mix gatehouse.hotfix.land` and `mix lagrange.ship`, runs the sync on the
  merged tree and commits what it rewrote as `specs: regenerate Ash sections`
  (`Gatehouse.MergeDrivers.ash_sections/2`) before any check, and
  `mix gatehouse.openspec.ash_sync --check` regenerates first on a checkout
  that is not the base, so a lane's precommit never fails on stale generated
  sections (`gates/FR-2000`).

## Impact

`packages/gatehouse`, `packages/gatehouse_openspec`, `packages/lagrange_loop`,
`ops`. A product configures nothing: its `readonly:` globs stay, and the
landing finds the generated regions by their markers.
