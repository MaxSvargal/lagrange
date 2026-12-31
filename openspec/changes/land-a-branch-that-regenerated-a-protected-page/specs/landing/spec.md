## ADDED Requirements

### Requirement: `landing/FR-017` - a landing judges a branch without its generated files

Before its guards a landing SHALL put each `merge=regenerate` file that the range changed back as the remote's `main` holds it, and after them it SHALL write those files by their writers. In a file with a generated Ash region this SHALL cover the region alone: when the text outside the region differs from `main`'s, the file SHALL stay as the range has it and the guards SHALL judge it. The `regenerate` merge driver SHALL merge the text outside the region and SHALL leave a conflict there. Every other path SHALL be judged as before.

#### Scenario: a branch rewrote a generated region of a protected page {#landing/FR-017/S1}
- **GIVEN** a protected page with a generated region, marked `merge=regenerate`, and a branch that changed the region by hand
- **WHEN** the branch lands
- **THEN** `main` holds the page as its writer writes it

#### Scenario: a branch edited the page beside its region {#landing/FR-017/S2}
- **GIVEN** the same page, whose region `main` changed since, a branch that changed the text outside the region, a branch that changed another protected file, and a third that changed neither
- **WHEN** they land in one batch
- **THEN** the first two are refused, each by the path it changed, and the third lands

#### Scenario: both sides changed one page {#landing/FR-017/S3}
- **GIVEN** two branches that changed the region of one page and different lines outside it
- **WHEN** they merge
- **THEN** the page holds both lines, and a line both sides changed stays a conflict
