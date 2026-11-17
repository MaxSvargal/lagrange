## MODIFIED Requirements

### Requirement: `verification/FR-1018` — a proposal's citations resolve

For each change created on or after this requirement's archive date, `mix openspec.check` SHALL resolve every backticked `path:line` citation in `proposal.md` and `design.md`, where the path holds a `.` before an extension or a `/`, so a citation of an extensionless file is resolved too. A path SHALL resolve as written from the root, or by a basename only one tracked file has. A missing file, an ambiguous basename, or a line past the file's end SHALL fail. A citation written `<repo>@<sha>:<path>:<line>` SHALL NOT be resolved. A Why with no citation, no cross-repository citation and no reference to a `## Evidence` section in the design SHALL fail.

#### Scenario: a line past the end {#verification/FR-1018/S1}
- **GIVEN** a new change citing `catches.ex:900` and `catches.ex` has fewer lines
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the citation and the file's length

#### Scenario: an ambiguous basename {#verification/FR-1018/S2}
- **GIVEN** a new change citing `mix.exs:3`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails and asks for a longer path

#### Scenario: a citation to another repository {#verification/FR-1018/S3}
- **GIVEN** a new change citing `axonn@13b01a9ef:ops/host/deploy.sh:179`
- **WHEN** `mix openspec.check` runs
- **THEN** the citation is not resolved and does not fail

#### Scenario: a Why that cites nothing {#verification/FR-1018/S4}
- **GIVEN** a new change whose Why has no citation and whose design has no Evidence section
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change

#### Scenario: an extensionless path is resolved {#verification/FR-1018/S5}
- **GIVEN** a tracked file `ops/bin/run-gate` of 20 lines and a new change whose Why cites `ops/bin/run-gate:30` and `ops/bin/run-gate:12`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails once, naming `ops/bin/run-gate:30` and the file's 20 lines, and the Why counts as citing a file

## ADDED Requirements

### Requirement: `verification/FR-1304` - a design answers the forward review

The required headings of a schema SHALL be the `###` headings under `## Forward review` in its `templates/design.md` whose prompt comment does not begin `Optional`. For each change created on or after this requirement's archive date, `mix openspec.check` SHALL fail a `design.md` that lacks a required heading of the change's schema under `## Forward review`, or holds one whose body, HTML comments removed, is empty or is `n/a:` with no reason after it, naming the change and each heading. A change with tasks and no `design.md` SHALL fail the same way, and a change whose schema's template has no `## Forward review` SHALL pass. The `Options` heading's body SHALL begin `One-way door:` or `Two-way door:` followed by a reason, else it fails the same way. The check SHALL judge only that each heading is present and answered, never what an answer says.

#### Scenario: a missing heading fails {#verification/FR-1304/S1}
- **GIVEN** a new change whose design's Forward review holds every required heading but `Recursion and re-entry`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change and `Recursion and re-entry`

#### Scenario: an n/a with no reason fails, one with a reason passes {#verification/FR-1304/S2}
- **GIVEN** two new changes whose designs answer `Security and tenancy` with `n/a:` and with `n/a: reads only files the repository tracks`, every other required heading answered
- **WHEN** `mix openspec.check` runs
- **THEN** it fails for the first change only, naming `Security and tenancy`

#### Scenario: an older change is not read {#verification/FR-1304/S3}
- **GIVEN** a change created the day before this requirement's archive date whose design has no Forward review
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for that change

#### Scenario: the optional heading may be left out {#verification/FR-1304/S4}
- **GIVEN** a new change whose design answers every required heading and has no `Grounding` heading
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for that change

#### Scenario: the Options heading opens with its door {#verification/FR-1304/S5}
- **GIVEN** two new changes, every other required heading answered, whose `Options` bodies are `Two-way door: one template line, reverted by one commit` and `We weighed three options`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails for the second change only, naming `Options`

### Requirement: `verification/FR-1305` - a change's citations are checked at commit

`mix precommit` SHALL run the citations check of `verification/FR-1018` and the forward review check of `verification/FR-1304` whenever the diff it judges holds a `proposal.md` or `design.md` of an open change, and SHALL skip both when it holds neither.

#### Scenario: a broken citation fails the commit gate {#verification/FR-1305/S1}
- **GIVEN** a staged new change whose `design.md` cites a line past the end of a tracked file
- **WHEN** `mix precommit` runs
- **THEN** it fails at the citations step naming the citation

#### Scenario: a diff with no change documents skips both {#verification/FR-1305/S2}
- **GIVEN** a staged edit to one package source file only
- **WHEN** `mix precommit` runs
- **THEN** neither the citations check nor the forward review check runs

### Requirement: `verification/FR-1306` - open work related to a topic is listed by its words

`mix gatehouse.openspec.related WORDS` SHALL print at most 10 entries, highest score first, ranked by the overlap of WORDS with each open change's name and `## Why` and with each living requirement's heading and body, each term weighted by its inverse document frequency over those entries. Each line SHALL give the score, the kind (`change` with its status, or `requirement`), the change name or requirement id, and its title or first Why line. Archived changes SHALL NOT be listed, an entry sharing no term with WORDS SHALL NOT be listed, and no WORDS SHALL be a usage error. It SHALL write nothing.

#### Scenario: a change and a requirement on the topic are listed with their ids {#verification/FR-1306/S1}
- **GIVEN** a fixture tree with an open draft `warm-the-slot-pool` whose Why speaks of warm slots, a living requirement `coding-loop/FR-447` on the warm slot pool, and an archived change on warm slots
- **WHEN** `mix gatehouse.openspec.related "warm slot pool"` runs
- **THEN** it prints `warm-the-slot-pool` with status `draft` and `coding-loop/FR-447`, and not the archived change

#### Scenario: a rare term outranks a common one {#verification/FR-1306/S2}
- **GIVEN** a fixture tree where `gate` appears in every entry and `tenancy` in one change only
- **WHEN** `mix gatehouse.openspec.related "gate tenancy"` runs
- **THEN** the change holding `tenancy` is listed first

#### Scenario: at most ten entries, and none for no words {#verification/FR-1306/S3}
- **GIVEN** a fixture tree with 15 open changes that each share a term with the words
- **WHEN** `mix gatehouse.openspec.related` runs with those words, and again with no words
- **THEN** the first run prints 10 entries, and the second exits non-zero with its usage line
