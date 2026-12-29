## ADDED Requirements

### Requirement: `gates/FR-1991` - library code filters no full read in Elixir

A source rule `elixir_filter` SHALL name each `Ash.read!`, `Ash.read` or
`Repo.all` (any alias ending in `Repo`) in a package's `lib/` whose
result is piped or passed straight into `Enum.filter`, `Enum.reject`,
`Enum.count`, `Enum.find`, `Enum.group_by` or `length`, with the fix: the
filter, aggregate or limit in the query (`Ash.Query.filter`, an aggregate
or calculation, `Ash.count`). A read that is mapped first, a filtered
query and a filter of a list that is not a read SHALL pass. Today's hits
SHALL be counted per file in the baseline `ops/baselines/elixir_filters.tsv`,
which only falls as `verification/FR-903` states: a file over its row, a
row above its count, a row whose file holds no hit, and a row the base's
copy lacks SHALL each fail.

#### Scenario: a full read filtered in Elixir is named {#gates/FR-1991/S1}
- **GIVEN** library code that pipes `Ash.read!()` into `Enum.filter`, passes `Ash.read!(Item)` to `length`, `Enum.count` and, through `Repo.all`, to `Enum.find`, and pipes `Repo.all` into `Enum.reject` and `Ash.read!` into `Enum.group_by` and `length()`
- **WHEN** the rule runs
- **THEN** it names each of those lines, each message naming `Ash.Query.filter` and `Ash.count`

#### Scenario: a filtered query and a mapped read pass {#gates/FR-1991/S2}
- **GIVEN** library code that reads through `Ash.Query.filter`, counts with `Ash.count!`, filters a list argument, and maps a read with `Enum.map`
- **WHEN** the rule runs
- **THEN** it names none

#### Scenario: the baseline only falls and admits no new file {#gates/FR-1991/S3}
- **GIVEN** a file with two hits counted at `2` in the base's baseline and a new file with one hit
- **WHEN** the rule runs with the row at `2`, then with a row for the new file, then at `1`, then at `3`
- **THEN** the first names only the new file's line, the second names the new row, the third names the file's two lines as over its row, and the fourth names the row as above its count
