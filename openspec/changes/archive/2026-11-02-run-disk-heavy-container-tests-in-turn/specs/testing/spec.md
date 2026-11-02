## ADDED Requirements

### Requirement: `testing/FR-935` — disk-heavy container tests on one machine take turns

Container tests whose writable layers reach hundreds of megabytes SHALL run
one at a time across every lane and worktree on the machine, so the Docker VM's
peak is the largest such test and not their sum. A holder that dies SHALL leave
nothing that blocks the next one.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it
