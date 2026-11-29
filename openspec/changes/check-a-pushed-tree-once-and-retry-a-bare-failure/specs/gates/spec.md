## ADDED Requirements

### Requirement: `gates/FR-066` - a non-trunk push checks each pushed tree once and retries a bare failure once

For a push with no trunk ref, the pre-push hook SHALL look up, for each pushed head, the last `openspec.check` verdict whose tree hash is that commit's tree and whose check build is the current one, SHALL print `pre-push: openspec.check passed on tree <short> (verdict <time>), not rerun` for each green one, and SHALL run `mix openspec.check` only when a pushed head has no green verdict. When a run exits non-zero and printed no finding line, the hook SHALL print `pre-push: openspec.check exited <code> with no finding; retrying once` and run it once more; a second failure SHALL fail the push naming both exits. A run that printed a finding SHALL fail the push without a retry.

#### Scenario: a pushed tree with a green verdict {#gates/FR-066/S1}
- **GIVEN** a lane head whose tree has a green `openspec.check` verdict of the current check build, pushed from a checkout whose working tree differs
- **WHEN** it is pushed to a non-trunk ref
- **THEN** the hook prints the passed line naming the tree and runs no check

#### Scenario: a bare failure is retried once {#gates/FR-066/S2}
- **GIVEN** a stub check that first exits 137 with no output, then exits 0
- **WHEN** a non-trunk push runs the hook
- **THEN** the hook prints the retry line naming 137 and the push goes on

#### Scenario: a finding is not retried {#gates/FR-066/S3}
- **GIVEN** a stub check that exits 1 printing one finding under `failed:`
- **WHEN** a non-trunk push runs the hook
- **THEN** the push fails after one run and the finding is printed
