Status: superseded by `split-the-testing-capability` (2026-11-06). Do not
implement this draft; `bring-the-other-specs-under-their-bytes-ceilings`
task 4.1 removes it. SCR-001 is rejected for that reason.

## Why

The testing capability's spec is 160,060 bytes on `main` (measured
2026-11-05), over its 160,000-byte row in the specs' `bytes:` ceiling. It
holds two subjects: the gate runner (which steps `mix precommit` and
`mix prepush` run, their budgets, caches and tables) and how tests are
written, linked and graded. Every archive that adds a gate requirement
grows the one file, and the ceiling exists so a spec reads in one sitting.
SCR-001 (`scr/001-testing-spec-is-over-its-byte-ceiling.md`) asks the
person to choose between splitting and raising the row; this draft is the
recommended option.

## What Changes

- A new `gates` capability takes the requirements about the gate runner
  and its steps, each keeping its id (`testing/FR-n` stays `testing/FR-n`
  until a later rename, which this change does not make).
- The testing spec keeps the requirements about writing, linking and
  grading tests.
- Both specs get a ceiling row at their moved size, set by the person,
  since the ceiling file is read-only to agents.

## Non-Goals

- Raising the testing row.
- Renumbering or rewording any requirement.
- Moving requirements of any other capability.

## Impact

- The testing spec, a new gates spec, the specs' `bytes:` ceiling, and
  `docs/agents/conventions.md`'s capability-to-package table.
