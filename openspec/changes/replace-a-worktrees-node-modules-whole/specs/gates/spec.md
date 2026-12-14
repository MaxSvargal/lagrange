## ADDED Requirements

### Requirement: `testing/FR-2068` - a worktree's node_modules is replaced whole or left as it was

The clone of the checkout's `assets/node_modules` into a worktree (`testing/FR-1184`) SHALL be built under a name of its own beside the target and renamed into place, so `assets/node_modules` is at every moment either the old directory or a whole clone. A clone into the same worktree that another process renamed into place first SHALL stand, and the call SHALL end as a success. A copy or rename that fails SHALL leave the old directory, remove what it built and print a note naming the target and the reason; it SHALL NOT raise and SHALL NOT fail the preparation.

#### Scenario: warms of one slot at once each succeed {#testing/FR-2068/S1}
- **GIVEN** a checkout whose `assets/node_modules` holds 40 packages of 40 files and a `.bin` link, and a worktree whose `assets/node_modules` holds an old package
- **WHEN** six processes clone the checkout's `node_modules` into that worktree at once
- **THEN** each ends `:ok`, the worktree's `assets/node_modules` holds exactly the checkout's files, and `assets` holds nothing else

#### Scenario: a failed clone is a note and keeps the old directory {#testing/FR-2068/S2}
- **GIVEN** a checkout whose `assets/node_modules` holds a file no one may read, and a worktree whose `assets/node_modules` holds an old package
- **WHEN** the clone runs
- **THEN** it ends `:ok`, stderr holds `note: <worktree>/assets/node_modules was not replaced`, the old package is still there, and `assets` holds nothing else
