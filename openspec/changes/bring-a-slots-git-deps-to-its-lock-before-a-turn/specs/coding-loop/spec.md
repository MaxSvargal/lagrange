## ADDED Requirements

### Requirement: `coding-loop/FR-2241` - a slot's git deps meet its mix.lock before a turn

After the runner checks a run's branch out in its worktree, and before the
run's first turn or an answer's turn, it SHALL compare the `HEAD` of each git
dependency checked out under `deps/<name>` with the commit the worktree's
`mix.lock` names. On a mismatch it SHALL bring that checkout to the locked
commit from a local source first: the repository root's `deps/<name>`, another
slot's of the same pool, or a warm seed's (`coding-loop/FR-446`) that holds
the commit, by a `git fetch` from it and a detached checkout. When no local
source holds it, the runner itself SHALL run its refetch (`mix deps.get`). It
SHALL record one `slot_deps_synced` event naming each dependency moved, its
old and new commit and its source. A mismatch left after the refetch SHALL
park the run before any turn with an ask that starts `harness:slot-deps`,
names each dependency and both commits, and opens an alert addressed to the
orchestrator; it SHALL NOT reach an agent's turn. A dependency `deps/` lacks
is left to the preparation (`coding-loop/FR-447`, `coding-loop/FR-448`).

#### Scenario: a stale dependency is taken from a local source {#coding-loop/FR-2241/S1}
- **GIVEN** a worktree whose `mix.lock` pins `dep` at commit N, whose `deps/dep` holds commit O after the first task's turn, and a repository root whose `deps/dep` holds N
- **WHEN** the runner starts the next task
- **THEN** `deps/dep` holds N before the turn, the refetch did not run, and one `slot_deps_synced` event names `dep`, O, N and the root's `deps/dep`

#### Scenario: a commit no local source holds goes to the runner's refetch {#coding-loop/FR-2241/S2}
- **GIVEN** a slot whose `deps/dep` holds O against a lock at N, and a local source that holds only O
- **WHEN** the slot's deps are brought to the lock
- **THEN** the refetch runs once, `deps/dep` holds N, the move names `deps.get` as its source, and a second pass fetches nothing

#### Scenario: a mismatch the refetch cannot mend parks for the orchestrator {#coding-loop/FR-2241/S3}
- **GIVEN** a worktree whose `deps/dep` holds O against a lock at N, no local source holding N, and a refetch that fails
- **WHEN** the runner starts the next task
- **THEN** the task's run is `waiting` of kind `harness` with an ask that starts `harness:slot-deps` and names `dep`, O and N, an alert addressed to the orchestrator is open, and the coder got no turn for that task
