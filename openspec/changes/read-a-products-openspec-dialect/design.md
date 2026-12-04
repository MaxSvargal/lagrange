## Context

`gatehouse_openspec` grew on Lagrange's and axonn's trees, which share one
dialect. The first product whose tree differs (see proposal.md, Why) has
bare requirement ids, `x-` metadata keys, a `criterion:` test tag, its own
schema directory, and agent docs in another language. Each difference is a
fixed pattern, not a new idea, so each is a setting, a looser match, or,
for the metadata keys, a rename on the product's side.

## Decisions

- **Bare ids are read without a setting.** A heading title that starts with
  a string matching `@id_shape` is that requirement's id, in backticks or not.
  Alternative: an `id_quotes:` setting. Two forms of one id are not two
  dialects worth configuring, so it is rejected.
- **The product renames its metadata keys; the package keeps one set.**
  RESHER's `x-` prefix guards nothing: its `.openspec.yaml` already holds
  the unprefixed `goal:` and `skip_specs:`, and a RESHER change with
  `status:`, `depends_on:`, `blast_radius:`, `autonomy:`, `stream:` and
  `milestone:` passes `openspec validate --strict` under RESHER's own
  `resher` schema (OpenSpec 1.11.0, probed on change 08 on 2026-11-05).
  Alternatives: a `metadata:` key map, or a callback module per product.
  Both keep a second spelling alive in every reader and writer, so they are
  rejected.
- **Metadata is parsed, and written one key at a time.** `Tree` keeps the
  metadata as text and `Status` reads `^status:` today, so a block list
  `depends_on:` is not read. `Gatehouse.OpenSpec.Metadata` parses with
  `yaml_elixir` and writes one line in place, which keeps comments that a
  dump of the parsed map would drop.
- **Key tags are a list in `tests:`.** The tags live in `gatehouse`'s test
  reader, so the setting does too. Alternative: products rename their tags.
  A product's existing tests can be the oracle of its move and closed to
  edits, so it is rejected.
- **The schema link never deletes a directory.** When `openspec/schemas` is a
  directory, each shipped schema it lacks gets a link at
  `openspec/schemas/<name>`, and a schema the product holds is left alone.
  This is what the package README already promises; today the code raises.
- **An empty input is `warned`.** `stop-the-gates-reporting-green` makes a
  check that could not run fail. A check that ran over nothing is the same
  failure in a quieter form: it proves nothing and reads as `ok`. It is
  `warned`, not `failed`, because a new project can have no requirements yet.

## Reuse record

- `@id_shape` in `scenario_links.ex:17` already defines an id; `Ids` reuses it.
- `Gatehouse.OpenSpec.settings/1` already holds `openspec:`; `proposed_contract:` joins it.
- The step outcomes of `stop-the-gates-reporting-green` (`ok`, `warned`,
  `failed`, `skipped`).

## Risks / Trade-offs

- **A bare id could match a heading that is not an id.** `@id_shape` needs
  `<capability>/FR-<n>`, which prose titles do not start with. A test holds
  one prose title that must not match.
- **`warned` on empty input changes today's output** for a product that points
  a check at an empty tree. That is the point: the run said `ok` and checked
  nothing.

## Enforcement

Each reading is in the check module that grades it (`Ids`, `Status`,
`ScenarioLinks`, `Gatehouse.Tests.SuiteChecks`, `Gatehouse.DocRules`), and
each check's step outcome comes from `stop-the-gates-reporting-green`'s
outcome type, so an empty read cannot print `ok`. A test per scenario
runs the check over a fixture tree in the other dialect.

## Resolved questions

- A ceiling row raised against the base ref is not failed by
  `bookkeeping`: `testing/FR-059/S5` keeps every raise unchecked, and the
  owner kept ceilings report-only (`give-every-ratchet-an-owner-and-an-end`
  adds only the expired or ownerless debt row as a failure). A product that
  wants raises made only by a person keeps that as its own step.
- A diff that touches protected paths is a generic step, specified in
  `grade-what-an-agent-changed` (`verification/FR-1003`), with a
  configurable base branch. This change does not add it.

## Implementation decisions

- **A bare id is read only at the start of the title** (1.1). The
  `\A`-anchored match reads `orders/FR-001 Title`; a backticked id anywhere
  in the title still counts. The test of `ids_test.exs` that called a bare
  id "not an id" contradicted `verification/FR-999` and now holds a prose
  title instead.
- **`key_tags:` defaults to `[:subject, :scenario]`, first present wins**
  (1.2). That is the order the reader used before. `SuiteChecks.tests/2`
  takes `key_tags:` from its caller and does not read `.gatehouse.exs`
  itself, since `gatehouse` alone cannot load the `openspec` extension.
- **`Status.status_of/1` is removed** (1.3). The tree parses each
  `.openspec.yaml` once and keeps `metadata` and `metadata_error`; a file
  that is not a YAML mapping is a `change status` finding. The removal is
  under `### Breaking` in the package changelog. `put/3` replaces the key
  line and the indented or `- ` lines under it, or appends the key; a
  string that would read back as another type is quoted.
  `Gatehouse.OpenSpec.Metadata` is `tier: :internal`.
- **In a product's schema directory only an absent or dangling entry is
  linked** (2.1). An entry under a shipped name that the product holds, a
  directory or a live link, is its override and is left alone. A regular
  file at `openspec/schemas` is still refused. The old test "a real
  directory is refused, not replaced" contradicted `verification/FR-1000`
  and now states the new behaviour.
- **An empty read is an advisory finding** (3.1). A blocking check has no
  way to warn, so `Gatehouse.Finding` gains `advisory: true`, and
  `Gatehouse.Finding.blocks?/2` is the one rule `run_check/2`, `StepRun`
  and the `Gatehouse.OpenSpec` aggregate use. What counts as read nothing:
  `Ids`, no id in a spec or a change; `Status`, no change open or archived
  (a mature tree with every change archived is not empty); `ScenarioLinks`,
  no scenario anchor, or no keyed test while no scenario is unlinked (an
  unlinked finding already fails and says so); `SuiteChecks`, no test
  under `test/` (a reported row of `:overlap`); `DocRules`, no rule
  paragraph in the configured docs (a reported note). An absent tree is
  read as empty, so `checks_test.exs`'s "every check passes" on a project
  with no tree now asserts that no check fails and each says what it read
  none of: a wrong `root:` is the case this requirement is for. The
  `SuiteChecks` and `DocRules` tests sit with their package, `gatehouse`,
  not in `ids_dialect_test.exs`.
- **`rule_words:` is a regex alternation of whole words** (3.2). A string
  is compiled as `\b(?:<words>)\b` with `iu`, since `\b` without the
  Unicode flag sees no word in Cyrillic; a `Regex` is taken as written.
  The pattern reaches every count of rules (`findings`, `check`,
  `rule_count`, `guard`, the report's `(unenforced)` count). Only
  `findings/3` takes it publicly; `main/2` reads the setting and calls
  private arities, so `check/2`, `guard/3` and `rules/1` keep their
  signatures and are test-only rows in `surface.baseline` now.
- **Decided while merging: the `orders` row in `cited_ids.tsv` rises to
  21.** The bare-id and scenario-link tests build fixture trees whose ids
  are `orders/FR-001` and `orders/FR-002`, which no spec holds. The
  ratchet absorbs fixture citations in its row, as it did for the 4 in its
  own test when `testing/FR-298` landed, so
  `mix gatehouse.openspec.cited --write` rewrote the row. Every other row
  was already at its count.

## Deferred

Cut by the owner's simplification review (2026-11-05).

- **The `openspec: [metadata:]` key map and the dialect write-back.** Was
  `verification/FR-999/S2` (a mapped status is read) and the mapped write
  of `verification/FR-1024/S1` (write `x-status:` back, add no `status:`).
  Reason: plain keys validate under RESHER's schema (Decisions), so RESHER
  renames its `x-*` keys once instead. The rename is RESHER's, in its move
  change 151: every open change's `.openspec.yaml`, the `x-status:` regex
  in its `mix.exs` (`change_status/1`), and the metadata line of
  `openspec/templates/author-brief.md`. Build the map when a product shows
  a key it cannot rename, for example one its own validator requires.
- What stays of `verification/FR-1024` is the parser and the in-place
  write without a map: `mix gatehouse.openspec.approve`
  (`keep-people-on-the-specs-and-agents-on-the-code`), the roadmap
  (`derive-the-roadmap-from-change-metadata`) and the contract reader
  (`infer-dependencies-from-contracts`) use it.
