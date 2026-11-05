## Context

`docs.rules` (`verification/FR-048`, `verification/FR-056`) measures the
agent docs and reports, without failing, a doc over its byte row, a rule
count off its recorded number, and more `(unenforced)` tags than the
ceiling (`testing/FR-059`). Lanes added text and rules faster than they
paid them down. This change pays the debt and states no new requirement,
so it uses the `lagrange-minimal` schema with `skip_specs: true`.

## Decisions

### D1. Rows do not rise

A doc comes under its row by moving text to the page that owns it, by
cutting a restatement, or by replacing a paragraph with a pointer to a
gate step or a test that already states it. Raising a row would hide the
debt the register names.

### D2. Old measurements leave the session's reading list

`docs/agents/measurements.md` is a log: it grows with every `MEASURED`
claim. It keeps the newest record per section it backs; older records
move to `docs/measurements/2026.md` under the same section headings.
`docs/measurements/` is outside `docs/agents/`, so `docs.rules` does not
count it and no session reads it at start. A rule that cites an old
record cites the new path.

### D3. Generated tables are not trimmed by hand

`codemap.md` and `gates.md` hold generated blocks between markers.
`tighten-ratchets-and-produce-derived-files` task 1.2 removes them. If it
has merged when this change runs, the two docs are only checked; if not,
only prose outside the markers is trimmed, by at least the excess, so
the two changes do not edit the same lines.

### D4. A rule count changes only with its rule

The two uncounted rule paragraphs are found with `git log -S` on
`docs/agents/` since `rules.count` last changed. Each is kept, with
`rules.count` set in a commit that names the paragraph, or folded into
the rule it restates. The unenforced ceiling falls by turning the
cheapest `(unenforced)` rule into a gate step or test citation.

## Reuse record

- `mix docs.rules` and `mix docs.rules --write` (`Gatehouse.DocRules`):
  the measure and the row writer, unchanged.
- `docs/agents/codemap.md`: the map of which page owns which topic, used
  to choose where moved text goes.
- Considered: a new `docs/agents/history.md` (rejected: it would be one
  more page with a row, read at start).

## Enforcement

`mix docs.rules` reports any doc still over its row; each task ends with
its doc absent from that report.

## Risks / Trade-offs

- **Cut text may carry a rule.** Each cut paragraph is checked for a
  `(check:` or `(unenforced)` tag first; a tagged paragraph moves, never
  disappears, unless D4 folds it.

## Open Questions

None.
