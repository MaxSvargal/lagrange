## Decisions

- **Report, not fail.** Matches every other ceiling since
  `report-size-ceilings-and-drop-the-raise-count`.
- **Counts, not lists.** A count changes only when a module crosses a line,
  so the file stays quiet.

## Reuse record

- `Gatehouse.SourceCache` for parsing, the `test.ceiling` reader and writer.

## Enforcement

Tests keyed `testing/FR-299/S1` to `S3`.

## Risks / Trade-offs

- **Generated templates count as long functions.** Mitigation: heredoc
  lines are excluded from the function length.
