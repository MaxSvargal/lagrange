## Context

`keep-repository-text-in-english` left three files under temporary
`text: [allow:]` entries, because `openspec/specs/**` is read-only to
agents and changes only by archiving a change (its task 4.1). The owner
decided on 2026-11-05 that one change translates them with zero change
in meaning. Read on `main` that day, the Cyrillic in the three files is
six lines in total, all inside scenario steps:

| File | Requirement | Scenario | Lines |
|---|---|---|---|
| `openspec/specs/agents/spec.md` | `agents/FR-489` | S1 | 2 |
| `openspec/specs/assets/spec.md` | `assets/FR-019` | S1 | 2 |
| `openspec/specs/assets/spec.md` | `assets/FR-023` | S1 | 2 |
| `openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md` | `agents/FR-489` (archived record) | S1 | 2 |

Every other line of these files is English already.

## Decisions

### D1. A Cyrillic name becomes its escapes plus a gloss

The point of each scenario is a non-ASCII name: a pattern filled from a
Russian product name, a `filename*` that carries a Russian file name.
Translating the word ("teapot") would drop that point, and naming it in
prose ("a Russian name") would make the scenario less exact. So each
Cyrillic run is written as the `\u{XXXX}` escapes of its letters, the
form the tests already use, and the first occurrence on a line gets an
English gloss: `(Russian "teapot", in Cyrillic)` for the product name,
`(Russian "cover", in Cyrillic)` for the PDF. The escapes decode to the
same code points as the original, so the scenario names the same name.

Each MODIFIED block carries the whole requirement as the main spec
holds it: the same heading (so `openspec archive` matches it), body and
every scenario with its id. The repository's other MODIFIED deltas do
the same (`hold-model-limits-for-an-unknown-region-or-price`).

### D2. The archived record is rewritten at archive, by an ASCII script

A delta names a capability, not a file, so no delta can reach
`openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md`;
`openspec validate --strict` has nothing to express it with. Editing
that file now would also fail the `text` step: its allowlist entry would
cover no Cyrillic any more, and a stale entry is a finding, while only a
person edits `.gatehouse.exs`. So the edit waits for the archive commit,
where the person also removes the entries.

The edit is `patches/archived-agents-spec.ed`, an `ed` script that
replaces lines 15 and 16 of the archived file with the same two lines
the `agents` delta holds. A unified diff was rejected: its removed lines
would put Cyrillic into this change's own tree and fail the `text` step.
The script was applied to a copy of the archived file on 2026-11-05 and
gives the expected file byte for byte.

### D3. The allowlist entries leave in the archive commit

After the archive, the main specs and the archived record hold no
Cyrillic, so both entries go stale in that same commit. The person
removes these lines from `text: [allow:]` in `.gatehouse.exs`:

```elixir
      {"openspec/specs/{agents,assets}/spec.md",
       "read-only to agents; a person translates them by keep-repository-text-in-english task 4.1"},
      {"openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md",
       "the archived record of openspec/specs/agents/spec.md; translated with it by keep-repository-text-in-english task 4.1"}
```

## Meaning check

Done on 2026-11-05 while drafting, in two passes.

**Mechanical.** `check/back-translate.pl DELTA SOURCE` drops each gloss,
decodes each `\u{XXXX}`, and compares each requirement block with the
source spec byte for byte. It reports per requirement:

| Delta | Requirements in the delta | Identical after back-translation | Drift | Source requirements not in the delta |
|---|---|---|---|---|
| `specs/agents/spec.md` vs `openspec/specs/agents/spec.md` | 1 (`agents/FR-489`, 2 scenarios) | 1 | 0 | 0 |
| `specs/assets/spec.md` vs `openspec/specs/assets/spec.md` | 2 (`assets/FR-019`, 3 scenarios; `assets/FR-023`, 2 scenarios) | 2 | 0 | 20 (English already, untouched) |
| the archived record after `patches/archived-agents-spec.ed` vs before | 1 (`agents/FR-489`, 2 scenarios) | 1 | 0 | 0 |

No line of either delta or of the `ed` script holds Cyrillic. Requirement
and scenario ids: 3 requirements and 7 scenarios carried, every id kept.

**Read side by side.** Each of the six changed lines was read against
its Russian original. "chainik" (`\u{0427}...`) glossed as "teapot" and "oblozhka" (`\u{043E}...`) as
"cover" are the plain dictionary senses; the gloss sits in parentheses
outside the name, so it adds no requirement. No drift was found, so
nothing was corrected.

## Reuse record (Principle XI)

- The `\u{XXXX}` form of the tests (`keep-repository-text-in-english` D8).
- `openspec archive` applying MODIFIED blocks; no new tooling for the
  main specs.
- `ed`, for the one file a delta cannot reach. Rejected: a unified diff
  (Cyrillic in its removed lines), a full copy of the archived file (a
  second `{#agents/FR-489/S1}` anchor in the tree for the id checks).

## Risks

- The `ed` script edits by line number. The archived record is history
  and does not change, and task 2.1 runs the back-translation check
  after applying it.
- Until this change archives, the two allowlist entries stay, and
  `keep-repository-text-in-english` task 4.1 stays open.
