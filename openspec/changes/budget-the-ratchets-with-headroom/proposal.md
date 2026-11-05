## Why

Every size and count ratchet in Lagrange is pinned to its exact measure
(`ratchet: :down`, zero headroom). An honest edit of a few hundred bytes
puts a doc over its row, and a gate run then prints findings about rows
the edit never touched. On 2026-11-05 a gate run on `main` reported 12
findings: ten agent docs over their rows, `rules.count` at 54 against 52,
and the unenforced count at 40 against 39. A lane then trimmed every doc
to its row, and after the next merge `gates.md` was 25 bytes over again.
Agents spend turns reading, trimming, raising and lowering rows instead
of doing their task. Measured over the last seven days, lanes outside
the ratchet work made about 490 ratchet tool calls a week and 11
commits touching only ratchet files, and 31% of 3226 gate runs carried a
ratchet warning (design.md, "Cost today"). The goal is that no agent
gets stuck on a ratchet it did not move.

## What Changes

- **A limit row has a band.** Each size kind declares a band of
  `max(pct, floor)`: 10% or 512 bytes for bytes, 10% or 1 for counts. A
  row records the measure plus its band, so a small honest growth passes
  without an edit. The `headroom:` count from `give-every-ratchet-an-owner-and-an-end`
  becomes a band with no percentage.
- **A row only falls past twice its band (hysteresis).** A write lowers a
  row only when it sits more than two bands above the measure, and then
  to the measure plus one band. This ends the few-byte lowering commits
  (89% of doc lowerings were smaller than one band).
- **Rows can pool files.** A glob row sums its files, so
  `docs/agents/testing*.md` is one budget of seven files that agents can
  move text between.
- **A finding goes to the diff that caused it.** A step's outcome counts
  only limits whose files or pools its diff touched. Every other overrun
  is listed by a new owner report, `mix gatehouse.limits`, which also
  ranks the docs by bytes times reads.
- **Tiers.** The always-loaded doc (`CLAUDE.md`, hot) fails a diff that
  takes it over its row. A warm doc is reported to the diff that touched
  it. Cold text (archives, design docs, `docs/measurements/`) has no row.
- **One cap for every capability spec.** The per-spec rows in
  `openspec/specs/bytes.ceiling` give way to one readability cap, like the
  design cap. **BREAKING** for any product reading that file.
- **A violation count is judged on the diff.** Complexity, hygiene, sync,
  quarantine and cited-id counts warn on a new hit in a file the diff
  touches; the global row is a trend the writer records and never compares
  on an unrelated diff. `rules.count` is dropped: the citation check
  already makes each rule a decision.
- **A raise above the band is a recorded decision.** A row that rises
  carries `# change: <id>`, and that change's design names the file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-059` gains the hot-tier exception, diff
  attribution and the raise annotation; `testing/FR-053` drops the
  `Ratchet-Raise:` trailer and turns its hit counts into trends.
- `verification`: `verification/FR-056` (doc budgets: bands, pools, tiers,
  no `rules.count`), `verification/FR-071` (one spec cap), and new
  `verification/FR-1090` to `verification/FR-1094` for bands with
  hysteresis, pools, diff attribution with the owner report, raise
  annotations and the hot tier.

## Impact

- `gatehouse`: `Gatehouse.Bookkeeping` (band, hysteresis, glob rows, raise
  check), `Gatehouse.DocRules`, `Gatehouse.SourceRules`, complexity and
  suite checks, a new `mix gatehouse.limits`, the merge driver.
- `gatehouse_openspec`: spec bytes check, raise-annotation check.
- Files: every `*.ceiling`, `docs/agents/bytes.ceiling`,
  `docs/agents/rules.count` (removed), `openspec/specs/bytes.ceiling`
  (removed by a person), `.gatehouse.exs` (person-owned edit).
- Out of scope: inventories (`surface.baseline`, `obligations.lock`,
  `pipeline_stages`, `spec_refs`, registries), which writers regenerate, and
  debt rows, which `give-every-ratchet-an-owner-and-an-end` dates.

## Consumers

- Axonn: `docs/agents/bytes.ceiling` and its per-app `test.ceiling`,
  `complexity.ceiling` and `options.ceiling` rows run the same checks today.
  Cost: one migration commit per product that adds each row's band and
  replaces the doc rows that pool; nothing else changes until a row is
  touched.
  Escape hatch: a kind declared `band: {0, 0}` keeps today's exact pin.
- Reelsberry: `connection.ceiling` and
  `openspec/internal-framework-references.ceiling` read the same loader.
  Cost: as for Axonn.
  Escape hatch: as for Axonn.

## Non-Goals

- Other places agents get stuck (hooks, commit-msg checks, formatting,
  monitors, permission refusals). `remove-the-places-agents-get-stuck`
  covers them.
- Dating limits. A dated debt row for a warm overrun was considered and
  rejected (design D6).
- Gating on reads. Read counts come from local transcripts and only rank
  the owner report.

## Related changes

- `remove-the-places-agents-get-stuck` (sibling lane): the other friction
  sources.
- `give-every-ratchet-an-owner-and-an-end`: headroom and kinds table this
  change generalises.
- `tighten-ratchets-and-produce-derived-files`: the green-run lowering this
  change slows with hysteresis.
- `bring-the-agent-docs-under-their-ceilings`: trimmed every doc to its
  row on 2026-11-05; with exact rows, `gates.md` was over again after the
  next merge. This change keeps a trimmed doc from tripping again.
- `split-the-testing-capability`: moves `testing/FR-059` to `gates`, and
  brings `testing` under the spec cap.
- `run-fewer-quieter-gates-within-a-budget`: quiet output, which this
  change complements by attributing findings.

## Metric

Ratchet tool calls per week in lanes whose task is not ratchet work, from
lane transcripts, and commits touching only ratchet files, from git log.
Today about 490 calls and 11 commits a week; target under 100 calls and
3 commits within two weeks of landing.
