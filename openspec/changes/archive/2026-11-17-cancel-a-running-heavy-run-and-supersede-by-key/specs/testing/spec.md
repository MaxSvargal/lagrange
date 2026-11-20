## ADDED Requirements

### Requirement: `testing/FR-1324` - cancel stops a running heavy run and frees its seat

`mix gatehouse.heavy cancel ID` on a running run SHALL stop the run's
command and every process descended from it, TERM first and KILL for any
that lives 10 seconds on, release the run's seat, and record the ticket as
ended with exit 130 and the note in the run's log, within 15 seconds of
the call. `wait ID` SHALL then return 130. A queued run SHALL be cancelled
as before. An ended or lost run SHALL be refused, exit 2, and left as it
is. A run that ends on its own as the cancel arrives SHALL keep its own
exit code and the cancel SHALL succeed.

#### Scenario: a running run and its children stop {#testing/FR-1324/S1}
- **GIVEN** a running run whose command starts a child process and a grandchild that sleep
- **WHEN** `cancel ID --note "bad base"` runs
- **THEN** within 15 seconds no process of the tree lives, the ticket is `ended` with exit 130, the log holds `bad base`, and `wait ID` exits 130

#### Scenario: the seat is free at once {#testing/FR-1324/S2}
- **GIVEN** one seat, a running run and a queued run behind it
- **WHEN** the running run is cancelled
- **THEN** the queued run is admitted and runs to its end without the orchestrator touching a pid

#### Scenario: a command that ignores TERM is killed {#testing/FR-1324/S3}
- **GIVEN** a running run whose command traps TERM and sleeps
- **WHEN** it is cancelled
- **THEN** it is KILLed after the grace, the ticket is `ended` with exit 130, and the seat is free

#### Scenario: an ended or lost run is refused {#testing/FR-1324/S4}
- **GIVEN** an ended run and a lost run
- **WHEN** each is cancelled
- **THEN** each call exits 2 naming the state and the ticket is unchanged

#### Scenario: a run that ends as the cancel arrives {#testing/FR-1324/S5}
- **GIVEN** a running run whose command exits 0 between the cancel's read of the ticket and its first signal
- **WHEN** the cancel completes
- **THEN** it succeeds, signals no process, and the ticket keeps exit 0

### Requirement: `testing/FR-1325` - a new enqueue supersedes the older run of its key

`mix gatehouse.heavy enqueue --supersede ...` SHALL, before it records the
new run, cancel by `testing/FR-1324` each queued or running run whose
command equals the new command and whose worktree root equals the new
run's or whose branch equals the new run's branch, a branch other than
`main`. Each cancelled run's log SHALL end with `superseded by <new id>`,
its ticket SHALL be `ended` with exit 130, and the new run SHALL be queued
behind no cancelled run. A run of another command, a run of `main` and a
run of another worktree and branch SHALL be left untouched. An enqueue
without `--supersede` SHALL cancel nothing but the queued ancestors of
`deployment/FR-386`.

#### Scenario: a running run of the same worktree is superseded {#testing/FR-1325/S1}
- **GIVEN** a running `mix prepush` run of a worktree
- **WHEN** `enqueue --supersede -- mix prepush` runs in the same worktree
- **THEN** the old run's log ends with `superseded by <new id>`, its ticket is `ended` with exit 130, its process tree is gone, and the new run is admitted and runs

#### Scenario: a queued run of the same branch in another worktree {#testing/FR-1325/S2}
- **GIVEN** a queued `mix prepush` run on branch `lane/x` of one worktree
- **WHEN** the same command is enqueued with `--supersede --branch lane/x` from another worktree
- **THEN** the queued run is `ended` with exit 130 and the note naming the new id

#### Scenario: another command or `main` is untouched {#testing/FR-1325/S3}
- **GIVEN** a running `mix test.lanes` run of the worktree and a running `mix prepush` run on branch `main`
- **WHEN** `enqueue --supersede --branch main -- mix prepush` runs in the same worktree
- **THEN** both runs are still running

#### Scenario: no flag, no supersede {#testing/FR-1325/S4}
- **GIVEN** a running `mix prepush` run of a worktree
- **WHEN** the same command is enqueued without `--supersede`
- **THEN** the running run is untouched and the new run waits

#### Scenario: the key names a run of another worktree and branch {#testing/FR-1325/S5}
- **GIVEN** a running `mix prepush` run of another worktree on another branch
- **WHEN** `enqueue --supersede --branch lane/y -- mix prepush` runs
- **THEN** that run is untouched
