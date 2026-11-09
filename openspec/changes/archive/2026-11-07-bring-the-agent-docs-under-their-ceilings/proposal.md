## Why

`mix docs.rules` on `main` at ebcf892d (run 2026-11-05) reports twelve
findings that lanes left behind (debt register items 64, 74 and 83).
`testing/FR-059` makes them reports, so nothing stops them growing:

| Doc | Bytes | Row | Over |
|---|---|---|---|
| `docs/agents/codemap.md` | 5,276 | 5,170 | 106 |
| `docs/agents/conventions.md` | 16,300 | 15,533 | 767 |
| `docs/agents/gates.md` | 16,594 | 14,767 | 1,827 |
| `docs/agents/measurements.md` | 8,293 | 5,768 | 2,525 |
| `docs/agents/testing-evidence.md` | 9,303 | 9,298 | 5 |
| `docs/agents/testing-fixtures.md` | 8,974 | 8,446 | 528 |
| `docs/agents/testing-practices.md` | 5,708 | 5,607 | 101 |
| `docs/agents/testing-runs.md` | 7,892 | 7,357 | 535 |
| `docs/agents/testing-tiers.md` | 3,551 | 3,548 | 3 |
| `docs/agents/testing.md` | 7,961 | 7,436 | 525 |

It also counts 54 rule paragraphs against 52 in `docs/agents/rules.count`,
and 40 `(unenforced)` rules against a ceiling of 39 in
`docs/agents/unenforced-rules.ceiling`. Every agent session reads these
docs, so each byte over is paid on every session.

## What Changes

- Each doc above is brought to or under its row by moving or cutting
  text, never by raising the row.
- Measurement records older than the newest per section move out of
  `docs/agents/measurements.md` into `docs/measurements/2026.md`, which no
  session reads at start.
- The two rule paragraphs added without a count change are each either
  kept, with `rules.count` set in the same commit naming them, or folded
  into an existing rule.
- One `(unenforced)` rule becomes a check or is dropped, so the count is
  at or under 39.
- Rows that fall are lowered with `mix docs.rules --write`.

## Non-Goals

- Raising any row in `docs/agents/bytes.ceiling` or
  `docs/agents/unenforced-rules.ceiling`.
- Moving the generated gate and codemap tables out of git: that is
  `tighten-ratchets-and-produce-derived-files` task 1.2 (`testing/FR-1039`).
- Changing `testing/FR-059`: ceilings stay reports.
- Editing RESHER's, Axonn's or Reelsberry's docs.

## Impact

- `docs/agents/*.md` named above, `docs/agents/bytes.ceiling`,
  `docs/agents/rules.count`, `docs/agents/unenforced-rules.ceiling`, a new
  `docs/measurements/2026.md`.
- A gate step or a test for the one rule that becomes enforced.
