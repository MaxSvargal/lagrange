## ADDED Requirements

### Requirement: `testing/FR-12194` — a database call in a loop or Elixir work over a read is refused in new code

`Gatehouse.SourceRules.DbInLoop` SHALL provide `db_in_loop`, naming an `Ash` read or write, a `Repo` call, a call to a module of `source_rules: [db_in_loop: [modules:]]` or a call to a function of the same file that makes one, inside an `Enum.map`, `each`, `reduce`, `flat_map`, `filter` or similar callback or a `for` body; and `filter_after_read`, naming an `Enum` filter, reject, find, sum, reduce or count over a variable bound from such a call in the same function. A file in the rule's `seams:` row SHALL pass; a file counted in the `db_in_loop: [baseline:]` file SHALL pass while its hits do not exceed its row, and a row above its hits or with none SHALL be reported.

#### Scenario: each shape is named, other loops are not {#testing/FR-12194/S1}
- **GIVEN** a callback that calls `Ash.get!`, a `for` body that calls `Ash.calculate!`, a capture of a configured module's function and a capture of a local function that reads
- **WHEN** `db_in_loop` scans them
- **THEN** each is named, and a read before a loop, a read in a generator and a pure callback are not

#### Scenario: Elixir work over a bound read is named {#testing/FR-12194/S2}
- **GIVEN** `rows = Ash.read!(q)` then `Enum.filter(rows, ...)`, and `with {:ok, rows} <- Ash.read(q), do: Enum.sum(rows)`
- **WHEN** `filter_after_read` scans them
- **THEN** both are named, and `Enum.filter` over a function argument is not

#### Scenario: only new hits fail {#testing/FR-12194/S3}
- **GIVEN** a baseline row of 1 for a file with 1 hit, a row of 1 for a file with 2, a seams row for a third file and a new file with a hit
- **WHEN** the rule runs
- **THEN** the second file's hits and the new file's are named, the counted and permitted files are not, and a row for a file with no hit is reported stale
