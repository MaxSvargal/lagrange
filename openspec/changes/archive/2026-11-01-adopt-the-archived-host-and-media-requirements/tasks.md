## 1. Requirements

- [x] 1.1 Add `deployment/FR-075`, `FR-076`, `FR-077`, `FR-078`, `FR-086`, `model-access/FR-055` and `FR-056`, and modify `deployment/FR-016` and `model-access/FR-046`. Verify: `mix openspec.check` passes. {no-behavior: spec text only}
  - Owner decision 2026-11-01: adopt the requirements into this repository's specs, allocate a new id on collision, write no new behaviour, and take a baseline row where no test really covers a scenario.
  - Decided 2026-11-01: `model-access/FR-054` becomes `FR-056`; the mapping and the code check are in design.md.

## 2. Links

- [x] 2.1 Tag the tests that grade a scenario, move the `FR-054` transcription citations to `FR-056`, and baseline the rest. Verify: `mix openspec.check` reports no unlinked scenario beyond the baseline. {no-behavior: tags and moduledocs only}
