## Context

See proposal.md - Why. Lagrange's `.gatehouse.exs` declares
`ratchet: :down` (headroom 0) for `**/*.ceiling`, `ops/baselines/*` and
`openspec/specs/obligations.lock`, so every limit row is pinned to the
exact measure the last write saw. `testing/FR-059` makes an overflow a
reported finding, never a failure, and since `give-every-ratchet-an-owner-and-an-end`
a reported finding ends its step `warned`. Every gate run prints every
overflow in the repository, whichever lane caused it.

## Inventory

MEASURED 2026-11-05 on `main` (`/usr/bin/git log` since 2026-10-15, the
start of the Lagrange-era ratchets: 2429 commits, 608 touching a ratchet
file, 115 touching only ratchet files). "Commits" counts commits touching
the family; "up / down" counts row value changes; "pure" counts commits
touching nothing else.

| Family | Counts | Rises by | Falls by | Raise needs | Over its row | Commits | Up / down | Pure |
|---|---|---|---|---|---|---|---|---|
| `docs/agents/bytes.ceiling` (17 rows) | bytes per agent doc | hand edit | `mix docs.rules --write`, to the exact size | nothing | warned | 53 | 38 / 13 | 7 |
| `docs/agents/rules.count` | rule blocks (52) | hand edit | write, exact | nothing | warned | 15 | 8 / 5 | 0 |
| `docs/agents/unenforced-rules.ceiling` | `(unenforced)` rules (39) | hand edit | write | nothing | warned | 6 | 1 / 4 | 0 |
| `openspec/specs/bytes.ceiling` (21 rows) | bytes per capability spec | a person (protected path) | `--write`, size rounded up to 1000 | a person | warned | 35 | 5 / 29 | 19 |
| `packages/*/test.ceiling`, `ops/test/test.ceiling` | test lines, sync, quarantine, polls, `hygiene_*` | hand edit | write | nothing (FR-053 text still names a trailer) | warned; hygiene hits on added lines fail | 69 | 37 / 36 | 5 |
| `packages/*/complexity.ceiling` (6 rows each) | modules over 400, functions over 40, long moduledocs, config keys, env vars, single-impl behaviours | hand edit | `--write`, only lowers | nothing | warned | 3 | 1 / 0 | 0 |
| `packages/*/options.ceiling` | options per package | hand edit | write | nothing | warned | 28 | 11 / 0 | 0 |
| `ops/baselines/cited_ids.tsv` | unheld cited ids per namespace | hand edit | hand lowering, asked for by the step | nothing | warned; added ids fail (FR-298) | 15 | 4 / 11 | 1 |
| `ops/baselines/framework_vocabulary.tsv` | old framework words | hand edit | write | nothing | warned | 17 | 3 / 6 | 3 |
| `ops/baselines/rule_tests.tsv`, `memory.tsv`, `role_options.ceiling` | rule tests, memory, role options | hand edit | write | nothing | warned | 7, 2, 2 | - | 0 |
| `packages/*/old-names.ceiling` (20 files), `connection.ceiling` | old names, connections | hand edit | write | nothing | warned | 2 to 4 each | - | 0 |

Out of scope, not limits: `surface.baseline` (279 file-commits),
`obligations.lock` (157), `pipeline_stages` (19), `spec_refs` (21) and
registries are inventories their writers regenerate (`tighten-ratchets-and-produce-derived-files`);
`unlinked_scenarios.baseline`, `compile_connected` and `boundary_opt_outs`
are debt with owners and dates (`give-every-ratchet-an-owner-and-an-end`).

Retired regimes, for the record: the `Ratchet-Raise:` trailer and
`ops/ratchet_raises.tsv` (94 commits since 2026-10-15, 31 pure; its last
ledger held 634 raises in 30 days over 41 files) went in c9dd49ed8 on
2026-10-20; `ops/domain_graph.tsv` (166 commits, 85 pure) went on
2026-10-28.

### How rows move

MEASURED 2026-11-05 from every row value change since 2026-10-15.

| Rows | Raises | Raises within `max(10%, 512)` | Within `max(5%, 256)` | Direction reversals | Lowerings smaller than one band |
|---|---|---|---|---|---|
| doc bytes | 72 | 61 (85%) | 52 (72%) | 58 of 146 (40%) | 66 of 74 (89%) |
| spec bytes | 31 | 21 (68%) | 15 (48%) | 24 of 120 (20%) | 77 of 89 (87%) |
| test lines | 31 | 27 within 10% (87%) | - | 12 of 84 (14%) | 10 of 37 |
| test sync | 13 | 7 within 2 | - | - | - |
| options | 10 | 7 within 2 | - | 0 | - |

A doc row changes direction four times in ten: an agent raises it, the
next green write lowers it to the byte, the next agent raises it again.

### Cost today

MEASURED 2026-11-05.

- Git log, last seven days (2026-10-30 to 2026-11-05): 971 commits, 150
  touching a ratchet file, 11 touching only ratchet files, 12 whose subject
  is trimming or raising a row.
- Gate ledger (`<git-common-dir>/gatehouse/ledger.tsv`, 2026-10-28 to
  2026-11-05, 3226 gate runs): 991 runs (31%) carried a ratchet-row
  warning; `docs.rules` warned in 358 of 1039 runs, spec bytes in 324 of
  1039; complexity warned in 564 of 1649 precommit runs, every time for
  the same cause (`gatehouse` `modules_over_400` 17 against 16), which no
  warned lane touched; the hygiene ceiling warned 550 times.
- Lane transcripts (100 subagent transcripts, 2026-11-03T17:51 to
  2026-11-05T16:23, 1.94 days, 14,174 tool calls): 295 calls touched a
  ratchet file or command. In lanes whose task was not ratchet work, 184
  (123 reading rows or findings, 47 running a check, 9 running a writer, 5
  editing a row): about 660 a week, or about 490 a week without the
  checks a lane runs anyway. Lanes whose task was ratchet work
  (`spec-gates`, `rp-ratchet-rows`, `rp-ratchets`, `rp-debt-specs`,
  `doc-ceilings`, this lane) made 1110 calls; that is an upper bound, since
  some of it built the machinery.
- On `main` today: 12 findings. Ten docs over their rows (`gates.md`
  +2210, `measurements.md` +2972, `conventions.md` +1035, and seven by 3
  to 535 bytes), `rules.count` 54 against 52, unenforced 40 against 39. One
  spec over: `testing` 160060 against 160000.
- Later the same day `bring-the-agent-docs-under-their-ceilings` landed
  on `main`: five commits touching the doc rows, 34 commits touching
  `docs/agents/`, one lane spent on it. Every doc was trimmed and its row
  written to the byte. After the next merge of `main`, `gates.md` was over
  again, 14767 against 14742, by 25 bytes, and the lane that lowered the
  row had to trim it again (`1b517380f`).

### What the new model saves

ESTIMATE from the measures above, to be checked by the proposal's metric.

- After the migration (below), no doc on `main` is over its row, and
  `gates.md` has 1450 bytes of room, not minus 25.
- In-band growth needs no edit: 85% of doc raises, 68% of spec raises and
  87% of test-line raises fall inside the band.
- Hysteresis removes 89% of doc lowerings and 87% of spec lowerings, so
  the green-run lowering commits `testing/FR-1038` would make stay rare.
- Attribution removes the repeated warnings: the complexity cause above
  would have warned only diffs touching `packages/gatehouse/lib`.
- Agent turns: about 80% of the 490 weekly non-check calls vanish, since
  they read or fix findings on rows the lane never moved; about 400 turns
  a week. Pure ratchet commits fall from 11 a week to 2 or 3. A trim lane like
  the one that landed `bring-the-agent-docs-under-their-ceilings`, and
  the spec-row SCRs, stop being needed.

## Goals / Non-Goals

**Goals:** a lane only ever sees findings it caused; a small honest edit
needs no ratchet work; a limit still rises only by a decision someone can
read.

**Non-Goals:** inventories and debt rows (above); the friction sources
`remove-the-places-agents-get-stuck` owns; making reads a gate input.

## Decisions

| | Option | Turns saved | Growth held | Cost | Chosen |
|---|---|---|---|---|---|
| D1 | four kinds: budget, violation count, debt, inventory | enables the rest | - | a key per kind | yes |
| D2 | band `max(10%, 512 B)` / `max(10%, 1)` inside the row | most raises | one band, once | one parameter | yes |
| D2' | percentage only | as D2 | less on small docs | - | no: a 3 KB doc gets 300 B |
| D3 | lower past two bands, to measure plus band | most lowerings | as D2 | - | yes |
| D3' | lower at any measure (FR-930 today) | none | tightest | flapping 40% | no |
| D4 | glob pools | moves inside a pool | per pool | glob rows | yes |
| D4' | one total for all docs | most | none per topic | - | no |
| D5 | diff attribution plus `mix gatehouse.limits` | all repeated reads | unchanged | base diff per step | yes |
| D6 | hot fails, warm warns, cold no rows | - | hot strictly | tier key | yes |
| D6' | dated debt row for a warm overrun | none | - | dates bumped | no |
| D7 | violation counts judged on the diff | repeated warnings | per hit | - | yes |
| D8 | raise names a change in its row tail | - | decisions recorded | one check | yes |
| D9 | read weighting in the report only | - | ranking | - | yes |

**D1. Four kinds.** A *budget* bounds a size (doc, test-line, option,
memory bytes or counts) and gets a band. A *violation count* (complexity,
hygiene, sync, quarantine, polls, unenforced rules, cited ids, rule tests,
old names, framework words) is judged on the hits a diff adds (D7). *Debt*
rows are dated by `testing/FR-929`. An *inventory* is regenerated exactly
by its writer. Only budgets and violation counts change here.

**D2. Band.** A kind declares `band: {pct, floor}`; the band of a measure
is `max(ceil(pct x measure), floor)`. 10% and 512 bytes fit 85% of past
doc raises; 5% and 256 fit 72%. The row records measure plus band, so the
check stays `measure <= row` and the row file still says the limit. The
existing `headroom: n` reads as `band: {0, n}`, and `ratchet: :down` as
`band: {0, 0}`, so `testing/FR-930` holds unchanged.

**D3. Hysteresis.** A write lowers a row only when `row - measure > 2 x
band`, then to `measure + band`. It reproduces `testing/FR-930/S3` (row
1000, measure 800, headroom 80 gives 880; measure 950 leaves 1000) and
applies to every lowering writer, `testing/FR-1038`'s green run
included. The width of two bands is the Schmitt-trigger choice: a row
lowered once cannot be lowered again until a band of text goes.

**D4. Pools.** A glob key sums its files: `docs/agents/testing*.md`
(seven docs, rows and sizes summing 52,827 after the trim, row with band 58,110).
Text moves between testing docs without a row edit. `CLAUDE.md` stays a
row of its own: a pool would let it borrow.

**D5. Attribution.** A step counts a limit finding only when the diff
against the run's base touches a file the row measures; a run with no
base (on `main`) counts every finding. The owner sees all rows in `mix
gatehouse.limits`. The task is named `limits`, not `budgets`, because
`Gatehouse.Budget` already means the machine load budget. Quiet output
(`run-fewer-quieter-gates-within-a-budget`) hides a finding a run already
printed, but the first print still lands on whichever lane runs first;
attribution is what makes it the causing lane.

**D6. Tiers.** Hot is what every session loads: `CLAUDE.md`, and
`AGENTS.md` where a product has one. Hot over its row fails the diff that
touched it, because each byte there is paid by every session. Warm docs
are reported to the touching diff. Cold text (archives, design docs under
`verification/FR-994`'s single 48 KB limit, `docs/measurements/`) has no
row. The recommended dated debt row for a warm overrun is rejected:
`give-every-ratchet-an-owner-and-an-end` D1 found that rows which expire
without meaning anything teach people to bump dates. Capability specs
follow `verification/FR-041` and `verification/FR-994`: one readability
cap for every spec, no per-spec rows.

**D7. Violation counts.** A new hit in a file the diff touches is warned
to that diff; hits elsewhere are not printed. Rows stay low-water marks
that writers only lower (`testing/FR-299/S2` unchanged), shown against the
count in `mix gatehouse.limits`. Hygiene keeps refusing added lines
(`testing/FR-053`) and cited ids keep refusing added ids (`testing/FR-298`);
`testing/FR-053`'s sentence that made a count over its row fail and
required a `Ratchet-Raise:` trailer, which no code has read since
c9dd49ed8, goes. A separate trend target was considered and rejected: the
row history already is the trend. `rules.count` is dropped: it pinned an
exact count by regex (15 commits since 2026-10-15) while the citation
check already makes each rule a decision.

**D8. Raising.** Growth inside the band needs nothing. A row raised above
its base value carries `# change: <id>`, the tail `Gatehouse.Bookkeeping`
already parses; gatehouse checks the tail is there, and
`gatehouse_openspec` checks the change exists and its design names the
file or glob. A commit trailer was rejected again: it is lost in squash and
invisible in the row. With bands, 15% of past doc raises would still need
this, each a real decision.

**D9. Read weighting.** `mix gatehouse.limits` orders docs by size times
the sessions that read them (`mix gatehouse.docs_reads`). Today the top
six docs carry 89% of 2,502,467 read-weighted bytes, and
`testing-fixtures.md`, one of the trimming targets, carries 26,922.
Transcripts are local, so reads rank the report and never feed a gate.

**Deferred.** A cold-tier reachability check: no orphaned doc was found.

### Prior art

SRE error budgets (a budget is allowed spend, and policy changes only
when it is exhausted); `size-limit` and Lighthouse performance budgets
(a per-bundle number with a warn and an error level); Sonar's "clean as
you code" (gate new code, trend the rest: D5, D7); hysteresis in control
(the Schmitt trigger: D3). In this repository: `verification/FR-041`'s
absolute cap, `verification/FR-994`'s single design limit, and
`Gatehouse.SkillBudget`'s pooled 560-word cap.

## Reuse record

- `Gatehouse.Bookkeeping`: adopted. `lower_line/4` takes a headroom; it
  takes the kind's band and the two-band test instead. Row tails
  (`# change:`) already parse.
- The ratchets kinds table in `.gatehouse.exs` (`testing/FR-930`):
  adopted; gains `band:`, and `tier:` for docs.
- `Gatehouse.DocRules`: adopted; gains glob rows and tiers, loses the
  rule count.
- `gatehouse_openspec` spec bytes (`--write` rounding to 1000, `--reset`):
  replaced by the cap.
- `verification/FR-041` and `verification/FR-994` caps: adopted as the
  pattern for the spec cap.
- `Gatehouse.SkillBudget`: adopted as the pattern for a pooled limit; its
  own fixed cap is unchanged.
- `mix gatehouse.docs_reads` (`verification/FR-1076`): adopted as the
  report's read source.
- `Gatehouse.Catches` ledger: adopted as the source of the metric.
- The base-ref diff the hygiene rules already compute: adopted for D5.
- `run-fewer-quieter-gates-within-a-budget` quiet output: kept, not
  enough alone (D5). Its move of complexity to Credo (`testing/FR-1031`)
  removes complexity rows if it lands first; D7 then covers what remains.
- External `size-limit` (npm): not adopted; it measures JS bundles.

## Migration Plan

A budget row becomes its old row plus the old row's band,
never a measure that is over today. One commit per repository.

| File | Today | After |
|---|---|---|
| `docs/agents/bytes.ceiling` | 17 exact rows (`main` after the merge) | `CLAUDE.md` hot 4750; pool `docs/agents/testing*.md` 58110 (sum 52827); baseline-and-collisions 5852, codemap 5682, conventions 17078, domain 4280, gates 16217, issue-tracker 4166, measurements 3838, skills 7993, triage-labels 3673 |
| `docs/agents/rules.count` | 52 | removed |
| `docs/agents/unenforced-rules.ceiling` | 38 | violation count, row kept as low-water mark |
| `openspec/specs/bytes.ceiling` | 21 rows | removed by a person; cap 160000 in `.gatehouse.exs` |
| `packages/*/test.ceiling` | exact | `lines` gains its band; sync, quarantine, polls, `hygiene_*` become violation counts |
| `packages/*/complexity.ceiling` | exact | violation counts, rows unchanged |
| `packages/*/options.ceiling`, `ops/baselines/memory.tsv`, `ops/baselines/role_options.ceiling` | exact | old row plus band |
| `ops/baselines/cited_ids.tsv`, `rule_tests.tsv`, `framework_vocabulary.tsv`, `packages/*/old-names.ceiling` | exact | violation counts, rows unchanged |
| inventories and debt files | - | unchanged |

After the migration no doc is over its row. Axonn and Reelsberry run the same migration
task in one commit each.

Rollback: revert the change's commits and restore each row file from the
base with `git show <base>:<file>`. Without a revert, `band: {0, 0}` on a
kind restores the exact pin and `tier:` removed makes every doc warm.

## Risks / Trade-offs

- [Docs grow by a band without anyone deciding] → the band is spent once:
  the row only rises by a recorded change (D8), and the report ranks the
  growth by reads.
- [Two lanes raise one row and the merge driver keeps the lower]
  (`verification/FR-050`) → the lost raise shows as a finding on the next
  diff that touches the file; raises are now rare.
- [A diff moves a file and attribution misses its overrun] → `mix
  gatehouse.limits` and base-less runs on `main` count every row.
- [A hot doc blocks a lane] → only a lane that edited it, with the size,
  the row and both ways out (trim, or `# change: <id>`) in the message.
- [`split-the-testing-capability` archives first and moves
  `testing/FR-059` to `gates`] → task 6.1 retargets the delta.
- [`verification` grows by about 6 KB, past its 105000 row] → reported,
  never failing; the row file goes in this change.

## Owner decisions

The specs and tasks assume the recommendation; each alternative changes
one number or one task.

1. Spec cap. A: 160000, so `testing` (160060) stays over until the split
   lands (recommended). B: 163840, so nothing is over today.
2. Hot set. A: `CLAUDE.md` and `AGENTS.md`, which every session loads
   (recommended). B: also the docs read in over a third of sessions
   (`conventions.md` 45, `codemap.md` 39, `testing.md` 35 of 100).
3. Hot overrun. A: fails the touching diff (recommended). B: warned like
   warm.
4. Migration. A: old row plus band, never rewarding an overrun
   (recommended). B: measure plus band, one formula with the writer; today
   it differs only for `gates.md` (16244, not 16217).

Decided 2026-11-06: A on all four. The spec cap is 160000, the hot set
is `CLAUDE.md` and `AGENTS.md`, a hot overrun fails the diff that
touches it, and a migrated row is its old row plus its band.

### Notes from the implementation

- `.gatehouse.exs` is protected, so the bands, the hot set and the spec
  cap wait on `person/001-declare-bands-tiers-and-spec-cap.patch` (task
  6.2). Until a person applies it every row keeps `{0, 0}` and nothing
  is hot.
- `Gatehouse.OpenSpec.SpecBytes` reads one `spec_cap:` when it is set
  and the per-spec `bytes:` rows otherwise. The `testing/FR-932` and
  `testing/FR-303` row scenarios hold only in the second mode; once the
  patch lands they describe a mode no repository uses, and a follow-up
  change removes them with the rows. The `S4` rounding test is deleted.
- A band is per kind, not per key, so `packages/*/test.ceiling` stays
  exact: its `lines` key would need a band the others must not get.
- With the cap live, `openspec/specs/testing/spec.md` is reported at
  160060 bytes against 160000 (measured 2026-11-06). The living spec is
  read-only to a lane, and trimming 60 bytes there would be undone by
  the archives: the open deltas on `testing` from this chain add about
  7.4 KB (`give-every-ratchet-an-owner-and-an-end` 2.1 KB,
  `tighten-ratchets-and-produce-derived-files` 4.1 KB, this change
  1.2 KB). `split-the-testing-capability` moves about 18.9 KB out, so it
  archives first; task 6.1 then moves this change's `testing/FR-059`
  delta to `gates`, and the spec lands near 148 KB, under the cap. The
  finding stays reported, never blocking, until then.
