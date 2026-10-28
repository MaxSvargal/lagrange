## 1. Ratchet

- [ ] 1.1 The source-id check and its ceiling. Verify: tests keyed `testing/FR-298/S1`; oracle: Lagrange's `agents` count is 683.
- [ ] 1.2 `id_next` skips cited numbers. Verify: test keyed `testing/FR-298/S2`; oracle: on today's tree it answers `deployment/FR-093` or later, never `FR-075`.
- [ ] 1.3 CHANGELOG Unreleased for gatehouse_openspec. Verify: `mix precommit` passes. {no-behavior: docs}
