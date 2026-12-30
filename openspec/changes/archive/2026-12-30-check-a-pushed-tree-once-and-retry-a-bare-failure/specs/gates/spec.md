## ADDED Requirements

### Requirement: `gates/FR-066` - a non-trunk push checks each pushed tree once

For a push with no trunk ref, the pre-push hook SHALL look up, for each pushed head, the last `openspec.check` verdict whose tree hash is that commit's tree and whose check build is the current one, SHALL print `pre-push: openspec.check passed on tree <short> (verdict <time>), not rerun` for each green one, and SHALL run `mix openspec.check` only when a pushed head has no green verdict.

#### Scenario: a pushed tree with a green verdict {#gates/FR-066/S1}
- **GIVEN** a lane head whose tree has a green `openspec.check` verdict of the current check build, pushed from a checkout whose working tree differs
- **WHEN** it is pushed to a non-trunk ref
- **THEN** the hook prints the passed line naming the tree and runs no check
