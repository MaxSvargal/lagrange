## 1. Ratchet

- [x] 1.1 The source-id check and its ceiling. Verify: tests keyed `testing/FR-298/S1`; oracle: Lagrange's `agents` count is 683.
  - Decided 2026-10-29: a sibling check, `Gatehouse.OpenSpec.CitedIds`, scans the files git does not ignore under `openspec: [trees:]` (untracked included, so a new file is counted before it is staged), outside the OpenSpec root, and holds ids against `ScenarioLinks.requirements/1` (living, active, upstream). The ceiling is `ops/baselines/cited_ids.tsv` under `openspec: [cited:]`, a `.tsv` so the bookkeeping merge driver already covers it. A fall is reported by a second, non-blocking check, `CitedIds.Lowered`; `mix gatehouse.openspec.cited --write` rewrites the rows. A failing namespace names its citations in files changed since `HEAD`, or all of them when none changed.
  - Oracle 2026-10-29: `agents` counts 683 under `packages/`, as the proposal measured, plus 7 under `ops/` (gates, source rules, `pipeline_stages.tsv`) and 4 fixture citations in the check's own test: the row is 694.
- [x] 1.2 `id_next` skips cited numbers. Verify: test keyed `testing/FR-298/S2`; oracle: on today's tree it answers `deployment/FR-093` or later, never `FR-075`.
  - Oracle 2026-10-29: `mix openspec.id.next deployment` answers `deployment/FR-097`.
- [x] 1.3 CHANGELOG Unreleased for gatehouse_openspec. Verify: `mix precommit` passes. {no-behavior: docs}
