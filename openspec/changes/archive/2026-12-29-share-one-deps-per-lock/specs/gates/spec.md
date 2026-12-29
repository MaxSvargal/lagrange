## MODIFIED Requirements

### Requirement: `testing/FR-1109` - one command makes a prepared lane worktree

`mix gatehouse.lane.new NAME [--base REF] [--dir PATH]` SHALL run `git
worktree add -b lane/NAME DIR BASE` (BASE defaults to `origin/main`, DIR to
`<repo>-wt/NAME` beside the main checkout), give DIR the shared `deps/` of
its lock and the shared dependency builds of `testing/FR-12195` and clone
the invoking checkout's other `_build/` content into DIR, copy-on-write
where the OS allows, run the once-per-lock preparation of
`testing/FR-1003` there, which installs the githooks, and print DIR. It
SHALL refuse, before changing anything, a name whose branch or directory
exists. A failed preparation SHALL keep the worktree and name it and the
failed step.

#### Scenario: a new lane worktree {#testing/FR-1109/S1}
- **WHEN** `mix gatehouse.lane.new one` runs in a checkout holding `deps/` and `_build/`
- **THEN** `lane/one` is checked out at the printed directory, which holds the checkout's `deps/` and `_build/` and the stamp of `testing/FR-1003`, and the preparation ran `mix deps.get` and `mix gatehouse.githooks` there

#### Scenario: an existing branch or directory {#testing/FR-1109/S2}
- **WHEN** the branch `lane/one` or the directory already exists
- **THEN** the command fails naming which, and no branch or directory is created

#### Scenario: a failed preparation {#testing/FR-1109/S3}
- **WHEN** `mix deps.get` fails in the new worktree
- **THEN** the command fails naming the directory and `mix deps.get`, and the worktree remains
