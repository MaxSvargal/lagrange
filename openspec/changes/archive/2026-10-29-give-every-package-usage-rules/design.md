## Decisions

- **Gate the file, not its content.** A missing file is the failure that
  happens; content quality is review's job.
- **Cheat sheets stay generated.** The alias is checked, not the output.

## Reuse record

- `usage_rules` and `spark.cheat_sheets`, already used.
- `Gatehouse.SourceRules` for the file check.

## Enforcement

Tests keyed `testing/FR-294/S1`, `S2` over fixture package trees.

## Risks / Trade-offs

- **Thin files.** Mitigation: `mix lagrange.gen.extension` writes the
  sections a usage rules file needs.
