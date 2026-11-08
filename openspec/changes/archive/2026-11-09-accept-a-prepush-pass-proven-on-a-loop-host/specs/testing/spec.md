## ADDED Requirements

### Requirement: `testing/FR-1111` - a pass proven in another checkout is imported when its tree is this one's

`mix gatehouse.passed.import <gate> <commit> --from <ssh-target>:<checkout-path>` SHALL read the remote `_build/<gate>.passed` and SHALL append a row for `commit` to the local `_build/<gate>.passed`, with a fourth column `from:<ssh-target>`, only when the remote row's tree equals the local tree of `commit` and the local tree has no tracked change at that commit. It SHALL otherwise exit 1 naming the reason (no row for the commit, a tree mismatch, a dirty tree, or the failed ssh read) and write nothing. `mix gatehouse.passed` SHALL accept a row of three or four columns alike, and its refusal SHALL name the import.

#### Scenario: a remote pass of this tree {#testing/FR-1111/S1}
- **GIVEN** a clean checkout at commit C and a remote record holding `prepush`, C and C's tree
- **WHEN** the import runs
- **THEN** the local record holds that row with `from:<target>` and `mix gatehouse.passed prepush C` exits 0; a remote with no row for C, or an ssh failure, exits 1 and writes nothing

#### Scenario: a tree mismatch {#testing/FR-1111/S2}
- **GIVEN** a remote row for C whose tree differs from C's local tree
- **WHEN** the import runs
- **THEN** it exits 1 naming the mismatch and the local record holds no row for C

#### Scenario: a dirty local tree {#testing/FR-1111/S3}
- **GIVEN** a tracked file changed since C
- **WHEN** the import runs
- **THEN** it exits 1 before reading the remote and writes nothing

#### Scenario: old records {#testing/FR-1111/S4}
- **GIVEN** a local record row of three columns, and another of four
- **WHEN** `mix gatehouse.passed` asks about C
- **THEN** both are accepted
