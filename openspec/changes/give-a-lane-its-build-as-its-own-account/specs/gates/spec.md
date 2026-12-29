## ADDED Requirements

### Requirement: `testing/FR-12277` - a lane for another account gets its build once, as that account

`mix gatehouse.lane.new NAME --account ACCOUNT` SHALL copy the invoking checkout's `deps/` and `_build/` content that
`testing/FR-1109` clones, write the rebased manifests of `testing/FR-9176` and run the preparation of
`testing/FR-1003` as ACCOUNT, through the account helper of `deployment/FR-076`, so ACCOUNT owns each file a compile in
the lane replaces. The build SHALL stand in `_build/ENV`, with no account's own build root beside it. Files hard-linked
from the shared dependency builds (`testing/FR-12195`) SHALL keep their owner. When ACCOUNT cannot write the new
worktree, the command SHALL fail before it copies, naming the worktree and the fix. When ACCOUNT cannot write the
repository's object store, the command SHALL say on stderr that ACCOUNT cannot commit there, and go on.

#### Scenario: the build is copied once, by the account {#testing/FR-12277/S1}
- **GIVEN** a built checkout and an account helper that records its calls
- **WHEN** `mix gatehouse.lane.new mine --account lane` runs
- **THEN** the build of each environment is copied by one call as `lane`, the manifests and the preparation are that account's too, and a compile in the lane compiles only what read the checkout's directory

#### Scenario: a worktree the account cannot write {#testing/FR-12277/S2}
- **GIVEN** an account that can write neither the new worktree nor the object store
- **WHEN** `mix gatehouse.lane.new shut --account lane` runs
- **THEN** it fails naming the worktree, the shared group and umask 002, stderr says `lane` cannot commit there, and no build was copied
