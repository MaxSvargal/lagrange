## ADDED Requirements

### Requirement: `gates/FR-1580` - no package names a product word outside a shrinking baseline

The gate SHALL fail on a line under `packages/*/lib`, `config` or `priv`
that matches a word of `.gatehouse.exs` `product_words`, word-bounded,
unless a row of `ops/baselines/product_names.tsv` covers it. A row whose
file no longer names its word SHALL fail until removed, and `mix fix`
SHALL remove it. A new row SHALL carry a kept reason.

#### Scenario: a new product word fails {#gates/FR-1580/S1}
- **GIVEN** `product_words` holds `(?i)studio` and a package file gains `def open_studio`, with `Studious` on another line
- **WHEN** the gate runs
- **THEN** it reports the `open_studio` line with the word and the baseline path, and not the `Studious` line

#### Scenario: a covered line passes and a stale row is removed {#gates/FR-1580/S2}
- **GIVEN** a baseline row for file A and word `Conversation`, and no row for file B
- **WHEN** A still names `Conversation` and B names none
- **THEN** the gate passes, and when A stops naming it the row fails and `mix fix` deletes it

#### Scenario: a row without a kept reason fails {#gates/FR-1580/S3}
- **WHEN** a row with reason `later` is added
- **THEN** the gate fails naming the row and the kept reasons
