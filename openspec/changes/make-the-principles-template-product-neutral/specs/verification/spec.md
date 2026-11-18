## ADDED Requirements

### Requirement: `verification/FR-1321` - a repository principle may not reuse a template numeral with other content

`mix gatehouse.openspec.check` SHALL read the owned numerals of the
shipped principles template and each `### <numeral>.` heading of the
repository's `openspec/principles.md`. A repository heading whose numeral
the template owns and whose title differs from the template's title for
that numeral SHALL be a blocking finding that names the file, the
numeral and both titles. The finding SHALL NOT be raised for a numeral
that an entry of `openspec: [principle_overrides:]` names with a
non-empty reason, and that entry SHALL be printed as an advisory finding
with its reason. An override entry without a reason, or one that names a
numeral the template does not own, SHALL be a blocking finding.

#### Scenario: a redefined numeral is refused {#verification/FR-1321/S1}
- **GIVEN** a repository whose `openspec/principles.md` holds `### XIII. Russian language and typography`, the template's XIII is `Extract, Don't Invent`, and no override names XIII
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with a finding naming the file, `XIII` and both titles

#### Scenario: free numerals and an own prefix pass {#verification/FR-1321/S2}
- **GIVEN** a repository whose principles use only `I`, `II`, `XIV` and `R1` headings
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** the numeral check reports nothing

#### Scenario: a declared override passes with its reason {#verification/FR-1321/S3}
- **GIVEN** the repository of S1 and `openspec: [principle_overrides: [%{numeral: "XIII", reason: "restated for the product's language"}]]`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** the numeral check blocks nothing and prints one advisory finding with `XIII` and the reason

#### Scenario: a bad override entry is refused {#verification/FR-1321/S4}
- **GIVEN** `openspec: [principle_overrides: [%{numeral: "XIII", reason: ""}, %{numeral: "IV", reason: "ours"}]]`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding for the empty reason and one for `IV`, which the template does not own
