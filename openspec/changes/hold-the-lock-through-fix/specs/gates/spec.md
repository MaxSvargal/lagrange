## ADDED Requirements

### Requirement: `testing/FR-1389` - a fix runs in the environments of its check and is judged again

A step's check and its `{:run, command}` fix SHALL run under the same
`MIX_ENV` values, given explicitly to each child `mix`. The `deps.unlock`
step SHALL judge `mix.lock` under `dev`, `test` and `prod`, SHALL fail
naming each row that all three leave unused, and its fix SHALL unlock
only those rows by name. After `mix fix` has run the fixes, it SHALL run
each step whose fix ran again. It SHALL exit non-zero, naming each step
that is still red with its finding, and SHALL print `fix: fixed` and
the step names only when all of them pass.

#### Scenario: a row only the test environment uses survives the fix {#testing/FR-1389/S1}
- **GIVEN** a project whose lock holds a row `extra` that no environment uses, and a row `pt` that only a `test`-only dependency of a path dependency uses
- **WHEN** `mix fix` runs the `deps.unlock` fix
- **THEN** `extra` is gone from `mix.lock`, `pt` is still there, and the step passes when run again

#### Scenario: a fix that does not clear its step fails the run {#testing/FR-1389/S2}
- **GIVEN** a step whose `{:run, command}` fix exits 0 and leaves the step red
- **WHEN** `mix fix` runs
- **THEN** it exits non-zero naming the step and its finding, and prints no `fix: fixed` line

### Requirement: `testing/FR-1390` - the lock holds every environment's dependencies

A `deps.locked` step, in the default `precommit` steps after
`deps.unlock`, SHALL run `mix deps.get --check-locked` under `MIX_ENV`
`dev`, `test` and `prod`, and SHALL fail naming each environment whose
resolution would change `mix.lock`, with the fix `mix deps.get`. The step
SHALL run only when the diff touches `mix.lock` or a `mix.exs`, and SHALL
pass for a project with no `mix.lock`.

#### Scenario: a lock without a test-only row fails {#testing/FR-1390/S1}
- **GIVEN** a project whose `mix.exs` declares `{:pt, only: :test}` and whose `mix.lock` has no `pt` row
- **WHEN** the `deps.locked` step runs
- **THEN** it fails naming `test` and `mix deps.get`

#### Scenario: a complete lock passes {#testing/FR-1390/S2}
- **GIVEN** the project of S1 after `mix deps.get`
- **WHEN** the step runs
- **THEN** it passes

### Requirement: `testing/FR-1391` - an agent moves the base branch only to a green tree

The `reference-transaction` hook that `mix gatehouse.githooks` installs
SHALL, in the `prepared` state, refuse an update of `refs/heads/<base>`
(`base:` of `.gatehouse.exs`, else `main`) to a commit C made under an
actor. The actor is `GATEHOUSE_ACTOR`, or `orchestrator` when that is
unset and `CLAUDECODE=1`, as for the gate events. The hook SHALL refuse
unless the verdict record (`testing/FR-1033`) holds a last verdict `ok`
of `precommit` or `prepush` for C's tree, or C is an ancestor of
`refs/remotes/origin/<base>`. The refusal SHALL name C, its tree, the
missing verdict, and `mix gatehouse.land` as the way to move the base.
`mix prepush` SHALL record an `ok` `prepush` verdict for the tree of
each pass it records (`testing/FR-940`). A person's update, a deleted
ref, any other ref and `GATEHOUSE_REF_GUARD=off` SHALL pass without
reading the record, and the hook SHALL start no `mix`.

#### Scenario: a fast-forward to a red tree is refused {#testing/FR-1391/S1}
- **GIVEN** a checkout on `main` and a lane commit C whose tree's last `precommit` verdict is `failed`, under `GATEHOUSE_ACTOR=orchestrator`
- **WHEN** `git merge --ff-only C` runs on `main`
- **THEN** git exits non-zero, `main` stays where it was, and the output names C and `mix gatehouse.land`

#### Scenario: the lander's move passes {#testing/FR-1391/S2}
- **GIVEN** a merge commit M whose tree holds an `ok` `prepush` verdict, under `GATEHOUSE_ACTOR=runner`
- **WHEN** `git update-ref refs/heads/main M <old>` runs
- **THEN** `main` is M

#### Scenario: a pull from origin and a person's move pass {#testing/FR-1391/S3}
- **GIVEN** a commit O that `refs/remotes/origin/main` holds with no verdict, and a local commit P with no verdict
- **WHEN** an actor runs `git merge --ff-only O`, and later a person with no actor and no `CLAUDECODE` runs `git merge --ff-only P`
- **THEN** both moves succeed

### Requirement: `testing/FR-1392` - hooks and gate tasks build the framework the product pins

When a checkout's kit file (`verification/FR-1300`) names no directory and
its `mix.lock` pins `lagrange` by `git`, the gatehouse Claude plugin's hooks
and git's `pre-commit` hook SHALL run each `mix` with `LAGRANGE_PATH`
unset. The plugin's session start SHALL print one line naming the dropped
value. A gate task (`precommit`, `prepush`, `fix`) started with an
inherited `LAGRANGE_PATH` under the same conditions SHALL run again
with it unset, as it does for its preferred environment, and SHALL
print one line naming the value it dropped. A kit file that names a
directory SHALL keep that value.

#### Scenario: an inherited path is dropped for a pinned product {#testing/FR-1392/S1}
- **GIVEN** a checkout with no kit file, a `mix.lock` that pins `lagrange` by `git`, and `LAGRANGE_PATH` set to another checkout
- **WHEN** the plugin's commit hook runs a gate step
- **THEN** the step's `mix` sees no `LAGRANGE_PATH`

#### Scenario: a gate task drops the inherited path {#testing/FR-1392/S2}
- **GIVEN** the checkout of S1
- **WHEN** `mix precommit` starts with `LAGRANGE_PATH` set
- **THEN** it prints a line naming the dropped path and runs its steps in a child with `LAGRANGE_PATH` unset

#### Scenario: a kit file still wins {#testing/FR-1392/S3}
- **GIVEN** the checkout of S1 whose kit file names an existing directory K
- **WHEN** the plugin's commit hook runs a gate step
- **THEN** the step's `mix` sees `LAGRANGE_PATH=K`

### Requirement: `testing/FR-1393` - the merging session runs the merge steps

`mix gatehouse.merge REF` SHALL run `git merge --no-ff REF` in the
checkout. When the merge stops on conflicts, it SHALL exit non-zero
naming them and `mix gatehouse.merge --continue`. Once the merge commit
exists, it SHALL run the steps of the `merge` gate of `.gatehouse.exs`
with `GATEHOUSE_MERGE_RANGE` set to the range of the commits it added.
It SHALL exit non-zero naming each red step and its fix until a run of
`mix gatehouse.merge --check` passes. `mix gatehouse.handback` SHALL
run the same steps over the merge commits between the base and `HEAD`,
and SHALL refuse the hand-back while one is red. A project with no
`merge` gate SHALL merge and pass.

#### Scenario: a merge that drops a line stops the session {#testing/FR-1393/S1}
- **GIVEN** a project whose `merge` gate holds a step that fails on a merge commit with no reviewed row, and a lane where `mix gatehouse.merge main` resolves into such a commit M
- **WHEN** the merge commit is made
- **THEN** the task exits non-zero naming the step and M, and `mix gatehouse.merge --check` passes once a later commit adds the row

#### Scenario: a hand-back over an unchecked merge is refused {#testing/FR-1393/S2}
- **GIVEN** the lane of S1 merged with bare `git merge` and no row
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it refuses, naming the merge step and M

### Requirement: `testing/FR-1395` - the preflight repairs deps that differ from the lock

The preflight SHALL compare the version that each locked hex package's
`deps/<name>/hex_metadata.config` records, and the commit at `HEAD` of
each git package's `deps/<name>` checkout, with `mix.lock`. On a
difference, or a missing directory, it SHALL run `mix deps.get` under
`MIX_ENV=test` and print one `environment:` line naming the first
differing packages. It SHALL report a gap with the repair command, and
no step SHALL start, only when that command fails.

#### Scenario: a stale package is fetched before the suites {#testing/FR-1395/S1}
- **GIVEN** a checkout whose `mix.lock` locks swoosh 1.30.0 and whose `deps/swoosh/hex_metadata.config` records 1.28.0
- **WHEN** the preflight runs
- **THEN** it runs `mix deps.get`, prints a line naming `swoosh`, and returns ok

#### Scenario: deps that match the lock are left alone {#testing/FR-1395/S2}
- **GIVEN** a checkout whose deps match its lock
- **WHEN** the preflight runs
- **THEN** it runs no `mix deps.get` and prints no deps line

### Requirement: `testing/FR-1396` - an advisory's fix is the smallest in-range bump that clears it

For an advisory on a locked package P, the `deps.audit` step SHALL name as
its fix the first of these whose trial resolution, in a copy of the
project's `mix.exs` and `mix.lock`, locks a version of P outside the
advisory's affected range: `mix deps.update P`, then `mix deps.update P Q`
for each locked package Q that depends on P, fewest lock rows changed
first. It SHALL name the plain `mix deps.update P` when none clears it.
`mix gatehouse.deps_audit --bump` SHALL apply each named fix on a new local
branch `advisory/<date>-<package>`, commit it through the commit gate with
the advisory in the message, and never push. The `loop_host` role SHALL
run it daily for each product on the host, and a day with no new advisory
SHALL create no branch.

#### Scenario: a transitive advisory names its parent {#testing/FR-1396/S1}
- **GIVEN** a lock with swoosh 1.28.0 holding idna 6.1.1 under an advisory fixed in idna 8.0.0, where swoosh 1.30.0 allows idna 8.0.0 within `mix.exs`'s range
- **WHEN** the `deps.audit` step runs
- **THEN** it fails naming idna, the advisory and `mix deps.update idna swoosh`

#### Scenario: the daily run commits the bump on a branch {#testing/FR-1396/S2}
- **GIVEN** the project of S1 on a clean `main`
- **WHEN** `mix gatehouse.deps_audit --bump` runs
- **THEN** a branch `advisory/<date>-idna` holds one commit whose lock has swoosh 1.30.0 and idna 8.0.0, `main` is unchanged and nothing is pushed

#### Scenario: a loop host runs the bump daily {#testing/FR-1396/S3}
- **GIVEN** a loop host inventory with one product
- **WHEN** the `loop_host` role renders its units
- **THEN** a timer runs `mix gatehouse.deps_audit --bump` in the product's checkout once a day
