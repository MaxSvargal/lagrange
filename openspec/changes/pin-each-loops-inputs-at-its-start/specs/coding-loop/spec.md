## ADDED Requirements

### Requirement: `coding-loop/FR-298` - a loop's inputs are pinned at its start, and every check reads the pin

A loop SHALL record at its start the commit of its base, the sha256 of
`mix.lock` at that commit and the sha256 of `.gatehouse.exs` at that
commit. The watch SHALL pass the commit it read; a person's `run` SHALL
read it once at start. Every check of the loop SHALL read the pinned
commit, or the fork point of the change's branch with it, and never
resolve the base's name: the gate's `--base`, the plan check, the
handoff, the finish prompt, the revert of a stable part, the staging
grade and the finish gate's rehearsal. Resuming or answering a run SHALL
load the loop's settings from the pinned commit; when their hash differs
from the pinned one, it SHALL not load them, SHALL leave the run waiting
and SHALL name both hashes. The pin SHALL move only
forward, to the newest commit of the base the branch holds, whenever the
runner's merge, a conflict merge a turn finished, or the landing's rebase
brought one in, recorded as a `base_merged` event with the old and the
new commit, before any check; the moved pin's settings hash SHALL be the
hash of `.gatehouse.exs` at its new commit, and the `base_merged` event
SHALL name both settings hashes when they differ. When a run's
worktree holds a `mix.lock` whose hash differs from the pinned one, the
runner SHALL fetch its dependencies, record `lock_moved` with both
hashes and pin the new hash, before any check. The finish gate's
rehearsal SHALL commit only the files the rehearsal itself wrote; any
other uncommitted file SHALL be kept under the run's ref and named in
the `rehearsed` event, never committed by the grader.

#### Scenario: the base moves during a loop {#coding-loop/FR-298/S1}
- **GIVEN** the simulation world of `coding-loop/FR-307`, a loop on change C pinned at commit A of `main`, and a push that moves `main` to B, which adds 1350 files, during C's first task
- **WHEN** C's task check and plan check run
- **THEN** the gate receives `--base` A or the fork point of C's branch with A, no finding names a file B added, and the tokens stay under the scenario's bound

#### Scenario: merging the base moves the pin {#coding-loop/FR-298/S2}
- **GIVEN** a loop pinned at A whose runner merges B into C's branch
- **WHEN** the next check runs
- **THEN** a `base_merged` event records A and B, the loop's pin is B, and the check receives B

#### Scenario: a moved lock is fetched before the check {#coding-loop/FR-298/S3}
- **GIVEN** a loop pinned with lock hash L1, and a task whose diff changes `mix.lock` to hash L2
- **WHEN** the task's check runs
- **THEN** the dependencies were fetched in the worktree first, a `lock_moved` event records L1 and L2, and the loop's lock pin is L2

#### Scenario: an answer runs on the pinned settings {#coding-loop/FR-298/S4}
- **GIVEN** a loop pinned at A whose `.gatehouse.exs` names gate G1, a waiting run, and a later commit on `main` that names gate G2
- **WHEN** the run's answer is delivered
- **THEN** the run's check runs G1

#### Scenario: the rehearsal commits only its own files {#coding-loop/FR-298/S5}
- **GIVEN** a finish whose rehearsal is current, and a worktree holding an uncommitted `lib/stray.ex`
- **WHEN** the finish gate grades the rehearsal
- **THEN** no commit holds `lib/stray.ex`, the run's ref holds it, and the `rehearsed` event names it

#### Scenario: a conflict merge a turn finished moves the pin {#coding-loop/FR-298/S6}
- **GIVEN** a loop pinned at A whose merge of base commit B into C's branch conflicts and is left to a turn
- **WHEN** the turn commits the resolved merge and the next check runs
- **THEN** a `base_merged` event records A and B, the loop's pin is B, and the check receives B or the fork point of the branch with B

#### Scenario: the landing's rebase moves the pin forward, never back {#coding-loop/FR-298/S7}
- **GIVEN** a loop pinned at B, a runner merge of `origin/green` at commit G that is an ancestor of B, and a landing that rebases C's branch onto base head D
- **WHEN** the merge runs and the landing grades the branch
- **THEN** no event moves the pin to G, a `base_merged` event records B and D before the grade, and the grade receives D

### Requirement: `coding-loop/FR-299` - a loop unit runs pinned code it never builds, from a build keyed by its content

The watch SHALL run each loop unit from a built checkout of the platform
code, keyed by content: in a repository that holds `packages/lagrange_loop`,
the git tree hashes, at the loop's pinned commit, of it and of each
package it depends on by path; in a product, the commit its `mix.lock`
at that commit pins for the dependency that holds the loop; and the sha256 of `mix.lock` at that commit, the OTP and Elixir
versions and the `MIX_ENV`. Loops whose keys are equal SHALL share one
built checkout, whatever their commits. A missing key SHALL be built in
a supervised unit of its own, never in the watch's tick: the build
SHALL write into a temporary directory under the state directory, then
rename it to `code/<key>` and make it read-only. A unit SHALL use only a
`code/<key>` directory; until it exists the tick SHALL record the loop's
start as waiting for its build and go on. A build that fails or dies
SHALL leave no `code/<key>`, and the next tick SHALL start it again. A
unit SHALL NOT compile, and SHALL share no build directory with the
watch or with any run's worktree. The environment a unit gives the
coder, the gate and the worktree's commands SHALL carry no `MIX_ENV` of
the unit's own. `gc` SHALL remove a built checkout that no running loop
uses and that is older than one day, and a temporary build directory
older than one hour.

#### Scenario: a held build lock does not stop a unit {#coding-loop/FR-299/S1}
- **GIVEN** the simulation world of `coding-loop/FR-307`, a process holding the build lock of the root checkout's `_build`, and two startable changes
- **WHEN** the watch ticks
- **THEN** both units start their first coder turn while the lock is still held, no unit compiles, and each change has one live loop

#### Scenario: the coder gets no unit's MIX_ENV {#coding-loop/FR-299/S2}
- **GIVEN** a unit started with `MIX_ENV=dev`
- **WHEN** its coder runs `mix test` in the run's worktree
- **THEN** the coder's environment holds no `MIX_ENV`, and the gate's holds `MIX_ENV=test`

#### Scenario: old checkouts are collected {#coding-loop/FR-299/S3}
- **GIVEN** built checkouts for keys K1 and K2, K1 two days old with no running loop, K2 used by a running loop, and a temporary build directory two hours old
- **WHEN** `gc` runs
- **THEN** K1's checkout and the temporary directory are gone and K2's stays

#### Scenario: a commit that leaves the loop's code alone reuses its build {#coding-loop/FR-299/S4}
- **GIVEN** a built checkout for commit A's key, and commit B on top of A that changes only `openspec/`
- **WHEN** the watch starts a loop pinned at B
- **THEN** B's key equals A's, no build unit starts, and the loop's unit runs from A's built checkout

#### Scenario: a torn build is never used {#coding-loop/FR-299/S5}
- **GIVEN** the simulation world of `coding-loop/FR-307` with the `truncate_build` fault scheduled during the build of key K
- **WHEN** the watch ticks until a loop on K starts
- **THEN** no unit ran from a partial directory, `code/K` appeared once, read-only and complete, and the build ran twice

#### Scenario: a product's loop is keyed by the platform commit its lock pins {#coding-loop/FR-299/S6}
- **GIVEN** a product repository with no `packages/lagrange_loop`, and its commits A and B whose `mix.lock` both pin the `lagrange` dependency at commit L, B changing only the product's `lib/`
- **WHEN** the watch starts a loop pinned at A and later one pinned at B
- **THEN** both keys are computed, from L, and equal, one build unit ran, and both units run from its built checkout
