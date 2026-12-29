## ADDED Requirements

### Requirement: `deployment/FR-487` - the loop host cuts a stable tag when green and the canary agree on one commit

The loop_host play SHALL install `/usr/local/bin/lagrange-stable-tag` beside `lagrange-green`. `lagrange-stable-tag MIRROR SHA` SHALL create the annotated tag `stable-YYYY-MM-DD` (the UTC date) on SHA in MIRROR when `refs/heads/green` of MIRROR is SHA and the last `canary` verdict row of the repository for SHA in the verdict stream has status `ok`; the annotation SHALL name the green proof and that row's id. It SHALL create no tag when green is elsewhere, when that row is absent or not `ok`, when a tag of that name already exists, or when a `stable-*` tag already names SHA, and in every case SHALL exit 0. `lagrange-green` SHALL run it after it moves green, and `lagrange-canary` after it writes an `ok` row, so whichever of the two finishes second cuts the tag.

#### Scenario: green and an ok canary row on one commit cut the tag {#deployment/FR-487/S1}
- **GIVEN** a mirror whose `green` is SHA and a stream holding an `ok` canary row for SHA
- **WHEN** `lagrange-stable-tag` runs for SHA
- **THEN** the mirror holds the annotated tag `stable-<today>` on SHA, naming green and the row's id

#### Scenario: no agreement cuts nothing {#deployment/FR-487/S2}
- **GIVEN** `green` names another commit, or the last canary row for SHA is `warned`, or there is no canary row for SHA
- **WHEN** `lagrange-stable-tag` runs for SHA
- **THEN** no tag is created and it exits 0

#### Scenario: at most one tag a day and one per commit {#deployment/FR-487/S3}
- **GIVEN** `stable-<today>` already exists on another commit, or a `stable-*` tag already names SHA
- **WHEN** `lagrange-stable-tag` runs for SHA with green and an ok row
- **THEN** no tag is created or moved

#### Scenario: the canary finishing second cuts the tag {#deployment/FR-487/S4}
- **GIVEN** a mirror whose `green` is already SHA
- **WHEN** `lagrange-canary` builds SHA with every product passing
- **THEN** the mirror holds `stable-<today>` on SHA
