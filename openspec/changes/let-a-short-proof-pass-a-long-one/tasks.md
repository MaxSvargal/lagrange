## 1. Confirm the wait

- [x] 1.1 {no-behavior: a reading; its result edits design.md} On dev1, read the log of the 113 s RESHER prepush of 2026-11-16 and its queue ticket, and record in design.md, Evidence, which seat or queue it waited for and the labels its waiting lines named. Verify the Evidence names the seat. If it was not a host seat, stop and say so in the hand-back, since `testing/FR-1315` then aims at the wrong wait. {tokens: 8000}

## 2. Predict (dropped)

- 2.1 Dropped 2026-11-17: superseded by `run-the-cheap-stage-before-a-seat-wait` (SCR-001, option 2, accepted 2026-11-17).

## 3. Short seats (dropped)

- 3.1 Dropped 2026-11-17: superseded by `run-the-cheap-stage-before-a-seat-wait` (SCR-001, option 2, accepted 2026-11-17).
- 3.2 Dropped 2026-11-17: superseded by `run-the-cheap-stage-before-a-seat-wait` (SCR-001, option 2, accepted 2026-11-17).

## 4. Measure

- 4.1 Dropped 2026-11-17: superseded by `run-the-cheap-stage-before-a-seat-wait` (SCR-001, option 2, accepted 2026-11-17).

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate let-a-short-proof-pass-a-long-one --strict`. Verify each exits 0. {tokens: 15000}
  Verified: each exits 0 on the tree of `stop-a-prepush-at-its-first-cheap-red` 4.1 (`id collisions: 0`, `openspec: clean`, the change valid). 2.1 to 4.1 are dropped (SCR-001).
