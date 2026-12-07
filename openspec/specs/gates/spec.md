# gates Specification

## Purpose
How a gate or hook run is split into lanes, records a pass, hands a lane back, merges a trial tree and shares a machine's slots.

## Requirements

### Requirement: `testing/FR-902` — every test lane passes its share of the cases

Every `mix test` lane the runner starts SHALL pass `--max-cases`, its own or
the budget's share, so the lanes that run at once add up to the budget's
cases.

#### Scenario: a single lane carries the cap {#testing/FR-902/S1}
- **WHEN** a table's `:single` lanes are run
- **THEN** each lane's command carries `--max-cases`, and the shares of the lanes at once add up to at most the budget's cases

### Requirement: `testing/FR-903` — a seed-repeat run holds a unit per test VM and compiles once

Each seeded `mix test` run of `package_repeat` and `product_repeat` SHALL
hold a unit of the shared pool, and a directory SHALL compile once per repeat
step.

#### Scenario: many changed packages stay within the pool {#testing/FR-903/S1}
- **WHEN** `package_repeat` runs over six changed packages with three seeds each and a pool of two units
- **THEN** no more than two `mix test` processes run at any moment

### Requirement: `testing/FR-904` — a runaway test VM is stopped and named

The lane runner SHALL sample the resident memory of each OS process it starts
and of that process's children, and SHALL kill one whose total passes a cap
(`GATEHOUSE_LANE_RSS_CAP`, default 4 GB). The lane SHALL fail with a message
naming the lane, its peak and the cap. The run SHALL record each lane's peak
for the budget.

#### Scenario: a lane over the cap fails naming it {#testing/FR-904/S1}
- **WHEN** a lane's process grows past a 100 MB cap
- **THEN** it is killed and the run fails naming the lane, its peak and the cap

### Requirement: `testing/FR-937` — a machine-wide share refuses a whole claim

A module SHALL NOT claim a machine-wide resource with `:exclusive`, because taking every unit at once starves against the other runs on the machine. The refusal SHALL name the share. It SHALL come before the claim waits, and when the kit's hook sees the declaration, as the module loads. A claim of units on the same share SHALL still be granted.

#### Scenario: a declaration fails its file as it loads {#testing/FR-937/S1}
- **WHEN** a module using the shares kit or the kit's data or conn case declares `shares: [name: :exclusive]` on a machine-wide resource
- **THEN** compiling it raises, naming the share

#### Scenario: a claim is refused without waiting {#testing/FR-937/S2}
- **GIVEN** a machine-wide resource with a unit held
- **WHEN** another process claims it with `:exclusive`
- **THEN** the claim raises at once, naming the share, and takes no unit

#### Scenario: other claims stand {#testing/FR-937/S3}
- **WHEN** a module declares a unit of a machine-wide resource, or `:exclusive` on a resource of its own run
- **THEN** the module compiles and its claim is granted

### Requirement: `testing/FR-1009` — a fresh checkout's first test run has its dependencies

A product's `test`, `precommit` and `prepush` aliases SHALL each start by
fetching the dependencies of the alias's environment when the product's
`mix.lock` names a dependency the deps directory lacks, and SHALL fetch
nothing otherwise. A generated app SHALL get the step, and the kernel's
upgrade SHALL add it to an existing product's aliases.

#### Scenario: the first test run after a dev fetch {#testing/FR-1009/S1}
- **GIVEN** a product whose only path to `lazy_html` is a Lagrange package's `only: :test` declaration, in a checkout where only `mix deps.get` has run
- **WHEN** `mix test` runs
- **THEN** `lazy_html` is fetched and the suite runs, with no `MIX_ENV=test mix deps.get` by hand

#### Scenario: a complete checkout fetches nothing {#testing/FR-1009/S2}
- **WHEN** every dependency the lock names is in the deps directory and `mix test` runs
- **THEN** no fetch runs

#### Scenario: the bump adds the step {#testing/FR-1009/S3}
- **WHEN** the kernel's upgrade runs on a product whose `test`, `precommit` and `prepush` aliases lack the step
- **THEN** each alias starts with it, and a second run changes nothing

### Requirement: `testing/FR-924` — a check that could not run is not a pass

A check that blocks SHALL fail when it could not reach its verdict, and name what stopped it. A report-only check that could not reach its verdict SHALL report it as `warned` or `skipped`, never `ok`. A gate configuration that names a path or glob matching nothing SHALL fail.

#### Scenario: a boundary check that cannot compile {#testing/FR-924/S1}
- **WHEN** a package fails to compile under the boundary check
- **THEN** the step fails and names the package

#### Scenario: a missing tool {#testing/FR-924/S2}
- **WHEN** the `openspec` CLI is absent during validation
- **THEN** the step fails and names the CLI

#### Scenario: a dead path {#testing/FR-924/S3}
- **WHEN** a gate names a baseline file that does not exist, or a glob matching no file
- **THEN** the step fails and names that entry

### Requirement: `testing/FR-925` — the push gate does not depend on one machine's hook

A checkout's hook path SHALL be checkable, and a path that is absolute or leads outside that checkout SHALL be a finding.

#### Scenario: a hook from another checkout {#testing/FR-925/S2}
- **WHEN** a checkout's hook path points into another checkout
- **THEN** the hook check fails and names both paths

### Requirement: `testing/FR-933` — a container a gate removes takes its volumes with it

A gate or test harness that removes a container SHALL remove the anonymous
volumes the container's image declares with it. A Postgres image declares one,
and a removal that keeps it leaves about 70 MB on the disk for every run.

#### Scenario: a removal that keeps the volumes {#testing/FR-933/S1}
- **WHEN** framework code or a script runs `docker rm` without `-v`
- **THEN** the gate fails and names the line

### Requirement: `testing/FR-1002` — installing the gates points git at their hooks

`mix gatehouse.install` SHALL add `gatehouse.githooks` to the product's
`setup` alias and run it. It SHALL keep a `core.hooksPath` that names a
directory outside any gatehouse's `priv/githooks`.

#### Scenario: a fresh install {#testing/FR-1002/S1}
- **WHEN** `mix gatehouse.install` runs in a checkout with no `core.hooksPath`
- **THEN** `core.hooksPath` names the gatehouse's `priv/githooks` relative to the top level, and the `setup` alias holds `gatehouse.githooks`

#### Scenario: a product's own hooks {#testing/FR-1002/S2}
- **WHEN** `core.hooksPath` names `.githooks` and `mix gatehouse.install` runs
- **THEN** `core.hooksPath` still names `.githooks`

### Requirement: `testing/FR-1043` - a push to main that removes a package a product still names is refused

Before a push to main, when the pushed range deletes or renames a
directory under `packages/`, the gate SHALL read the `mix.exs` files of
each product in the canary file and SHALL refuse the push when one of
them names the removed package as a dependency. The refusal SHALL name
the product, the file and line, the package and the commit that removed
it. The check SHALL read the products' dependency lists without
building them. A product that cannot be fetched SHALL be reported as
unchecked and SHALL NOT refuse the push. A range that removes no
package SHALL skip the check.

#### Scenario: a removed package a product still names {#testing/FR-1043/S1}
- **GIVEN** a pushed range whose commit deletes `packages/lagrange_platform`, and a canary product whose `apps/app/mix.exs` lists `{:lagrange_platform, ...}`
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming the product, `apps/app/mix.exs` and its line, `lagrange_platform` and the commit

#### Scenario: no product names it {#testing/FR-1043/S2}
- **GIVEN** a pushed range that deletes a package no canary product lists
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

#### Scenario: a product out of reach {#testing/FR-1043/S3}
- **GIVEN** the range of S1 and a canary product that cannot be fetched
- **WHEN** the pre-push to main runs
- **THEN** that product is reported as unchecked, and the push is refused only for the products the check could read

### Requirement: `testing/FR-1044` - a change that breaks a product without a Breaking entry is named

When the canary reports a product failing at the pushed head, it SHALL
name each package that the pushed range changed whose `CHANGELOG.md`
gained no line under a `### Breaking` heading in that range. A failing
product with every changed package's Breaking entry present SHALL be
reported as before.

#### Scenario: a breaking change without its entry {#testing/FR-1044/S1}
- **GIVEN** a pushed range that changes `packages/gatehouse_openspec/lib` and adds no line under `### Breaking` in its `CHANGELOG.md`, and a canary product whose precommit fails at the head
- **WHEN** the canary runs
- **THEN** its report names `gatehouse_openspec` as missing a Breaking entry, beside the product's failing step

#### Scenario: the entry is there {#testing/FR-1044/S2}
- **GIVEN** the range of S1 adding a line under `### Breaking` in `packages/gatehouse_openspec/CHANGELOG.md`
- **WHEN** the canary runs
- **THEN** its report names the failing product and step, and no missing entry

### Requirement: `testing/FR-1052` - the package surface step reuses what an unchanged file told it

`package_surface` SHALL derive each file's facts in one parse and one
walk, keep them in the gate's content-keyed source cache, and read them
back for a file whose content and scanning module are unchanged. Its
findings SHALL be the findings it reports without the cache.

#### Scenario: a second run parses nothing {#testing/FR-1052/S1}
- **GIVEN** a fixture repository of two packages, one naming the other's export, after one `package_surface` run
- **WHEN** the step runs again with no file changed
- **THEN** no file is parsed and the findings equal the first run's

#### Scenario: an edited file is read again {#testing/FR-1052/S2}
- **GIVEN** the fixture of S1 after one run
- **WHEN** the consumer file stops naming the export and the step runs again
- **THEN** only that file is parsed and the export is reported unused

### Requirement: `testing/FR-1054` - the boundary step reports a violation without a forced recompile

`boundary.packages` SHALL report every Boundary violation of a package
whose build is current, without recompiling the package's unchanged
modules, and SHALL report the same violations as a forced recompile.

#### Scenario: a violation in an unchanged module {#testing/FR-1054/S1}
- **GIVEN** a fixture package compiled once, with a module that calls another boundary's private module
- **WHEN** `boundary.packages` runs with no source changed since that compile
- **THEN** it fails naming the module and the call, and no module of the package is recompiled

#### Scenario: no build yet {#testing/FR-1054/S2}
- **GIVEN** the fixture package of S1 with no `_build`
- **WHEN** `boundary.packages` runs
- **THEN** it compiles the package and fails naming the same module and call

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

### Requirement: `testing/FR-1119` - precommit runs the whole-tree guards a diff can break

`mix precommit` SHALL run every `ops/test` file that declares `@moduletag closure: :tree` when the diff touches a source the tree key covers and the file's key holds no recorded pass, SHALL record the pass it gets, and SHALL run none of them otherwise. A whole-tree guard that reads the package trees SHALL declare the tag.

#### Scenario: a package edit selects the guards {#testing/FR-1119/S1}
- **GIVEN** a recorded pass for each `closure: :tree` file in `ops/test`
- **WHEN** a file under `packages/*/lib` changes
- **THEN** the guards named `package_tests_test.exs` and `package_names_its_dependencies_test.exs` have no recorded pass and the step selects them

#### Scenario: an unchanged tree runs none {#testing/FR-1119/S2}
- **GIVEN** every `closure: :tree` file in `ops/test` has a recorded pass under its current key
- **WHEN** `mix precommit` runs
- **THEN** the step selects no file

#### Scenario: the step is scoped to the sources {#testing/FR-1119/S3}
- **GIVEN** a diff touching only `docs/`
- **WHEN** `mix precommit` plans its steps
- **THEN** `tree_guards` is unaffected by the diff, and it is affected by a diff touching `packages/lagrange_engine/lib`

### Requirement: `testing/FR-1053` - a no-op compile rewrites no build file

A `mix compile` at the repository root with no source, configuration
or dependency changed since the last compile SHALL write no file under
`_build/` and SHALL consolidate no protocol.

#### Scenario: twice in a row {#testing/FR-1053/S1}
- **GIVEN** a workspace compiled once in the test environment
- **WHEN** `MIX_ENV=test mix compile --verbose` runs again
- **THEN** it prints no `Consolidated` line, and no file under `_build/test` has a newer modification time than before the run, except `compile.boundary_view_v2` files whose bytes are unchanged

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout made with no `GATEHOUSE_ACTOR` SHALL be
made without waiting for the gate. The gate SHALL run on the new commit
in the background and record a verdict keyed by the commit's tree hash,
in the one record the hand-back and the land step also read. A commit
made with `GATEHOUSE_ACTOR` set is judged inside the commit
(`testing/FR-1344`); its tree then holds a verdict and the background
gate SHALL start nothing for it. A further commit on top of a commit
whose verdict is red SHALL be refused, naming the red commit, its failed
steps and the first finding of each. The `readonly`, `test_integrity`
and contract guards SHALL still run before a commit with no actor, with
`GATEHOUSE_ACTOR=agent`; for a commit with an actor they run as steps of
the gate inside the commit. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step sleeps 30 s
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** the commit exists within 5 s, and within 60 s a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the hook refuses it, naming the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it

### Requirement: `testing/FR-1034` - a lane ends with a trial merge

`mix gatehouse.handback` SHALL refuse a checkout with uncommitted or
untracked work, naming the paths. Otherwise it SHALL merge the base
branch into a throwaway worktree of the lane's head, run the whole-tree
checks there, record the verdict under the merged tree's hash in the
verdict record and remove the throwaway worktree.

#### Scenario: uncommitted work {#testing/FR-1034/S1}
- **GIVEN** a lane worktree with a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming `lib/a.ex`, and merges nothing

#### Scenario: a break only the merge shows {#testing/FR-1034/S2}
- **GIVEN** a lane that calls a function the base has since removed, each branch green alone
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming the compile error from the merged tree, and the lane's worktree is unchanged

#### Scenario: a clean merge {#testing/FR-1034/S3}
- **GIVEN** a lane whose merge with the base passes every whole-tree check
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 0, the verdict is recorded under the merged tree's hash, and no throwaway worktree remains

### Requirement: `testing/FR-1035` - a checkout runs its own agent hooks

A Lagrange checkout SHALL carry agent settings that enable its own
plugin hooks. An agent's write to a change's `contract.yaml` SHALL be
refused with a message naming the SCR template, unless the change is a
draft by `verification/FR-1342`. A session started in a checkout that
differs from the session's project directory SHALL be told so at start,
with the checkout's path.

#### Scenario: a contract write {#testing/FR-1035/S1}
- **GIVEN** a Lagrange checkout with its settings, an agent session, and the change `x` at `status: approved`
- **WHEN** the agent writes `openspec/changes/x/contract.yaml`
- **THEN** the write is refused, and the message names `openspec/templates/scr.md`

#### Scenario: another repository's session {#testing/FR-1035/S2}
- **GIVEN** a session whose project directory is another repository and whose working directory is a Lagrange worktree
- **WHEN** the session starts
- **THEN** the start context names both paths and says Lagrange's hooks are not active

#### Scenario: a draft's contract write {#testing/FR-1035/S3}
- **GIVEN** a Lagrange checkout with its settings, an agent session, and the change `x` at `status: draft` in the working tree and absent from `HEAD`
- **WHEN** the agent writes `openspec/changes/x/contract.yaml`
- **THEN** the write passes

### Requirement: `testing/FR-1036` - a lane's brief comes from its change

`mix gatehouse.brief --change <id>` SHALL print, for the contexts the
change's tasks and impact name, what `Gatehouse.Brief` prints for one
context, plus the doc rules whose paths those contexts hold. It SHALL
print nothing about other contexts.

#### Scenario: a one-context change {#testing/FR-1036/S1}
- **GIVEN** a fixture change whose tasks name only `packages/lagrange_kernel/lib/lagrange/outbox.ex`
- **WHEN** `mix gatehouse.brief --change fixture` runs
- **THEN** it prints the outbox context's layer, exports, resources and test command, and no other context's name

### Requirement: `testing/FR-1172` - a process check the tree already passed is not run again

A green `mix openspec.check` SHALL append an `openspec.check` verdict,
`status` `ok`, to the verdict record, keyed by the hash of the working
tree it checked (`Gatehouse.Gates.tree_hash/1`) and a hash of the
compiled modules the checks run from, and naming the commit where HEAD
left the base (`Gatehouse.Base.fork/2`) and the actor
(`Gatehouse.Actor.current/0`), and SHALL append none when a check
fails or when the working tree is not that tree after the run.
Before running a check, `mix openspec.check` SHALL print
`openspec.check: passed on tree <short>, nothing to rerun`, run no
check and exit 0 when the record's last `openspec.check` verdict on
the current working-tree hash is green and names the same check
build, fork commit and actor. With `--all`, a red verdict, no
verdict, another check build, fork commit or actor it SHALL run every
check over every open change, archived change and spec.
`mix prepush` SHALL run `mix openspec.check --all`.

#### Scenario: a second run on the same tree runs nothing {#testing/FR-1172/S1}
- **GIVEN** a green `mix openspec.check` recorded on the working tree
- **WHEN** `mix openspec.check` runs again on the same tree with no `--all`
- **THEN** it prints `openspec.check: passed on tree <short>, nothing to rerun`, runs no check and exits 0

#### Scenario: an edit, a failure or --all runs every check {#testing/FR-1172/S2}
- **GIVEN** a green `mix openspec.check` recorded on a tree
- **WHEN** a change's `tasks.md` is edited, or `--all` is given, or the last verdict on the tree is red or names another check build, fork commit or actor
- **THEN** every check runs, and a run whose check fails appends no verdict

#### Scenario: a broken change outside the diff still fails {#testing/FR-1172/S3}
- **GIVEN** a branch whose diff touches one change, and another open change, untouched by the diff, that holds a file no change may hold, and a green `openspec.check` verdict recorded on the tree
- **WHEN** `mix openspec.check --all` runs, as `mix prepush` runs it
- **THEN** it fails naming the other change's file

### Requirement: `testing/FR-1176` - a product in the Lagrange tree is built from the commit under test

The canary file SHALL accept a product declared by a directory of the
Lagrange checkout (`path:`) in place of a git source. The canary SHALL
copy that directory as the checkout's `HEAD` holds it into the
product's working directory under `tmp/canary/`, with no clone and no
git credentials, commit the copy in a repository of its own, and drop
the files the commit no longer holds while keeping the product's
`deps` and `_build`. It SHALL build that product with the steps,
results and `blocking:` rule of a cloned product (`testing/FR-295`),
with `LAGRANGE_PATH` set to the checkout and `GATEHOUSE_PATH` set to
the checkout's `packages` directory. The step's recorded input for such
a product SHALL be the directory's tree at `HEAD`, and the removed
package refusal (`testing/FR-1043`) SHALL read its `mix.exs` as it
reads a cloned product's. The canary file SHALL name the in-repo
example product `examples/gatehouse_phoenix` as blocking.

#### Scenario: an in-repo product builds from the commit with no clone {#testing/FR-1176/S1}
- **GIVEN** a checkout whose canary file declares `fixture: [path: "example"]`, and a file under `example/` that is not committed
- **WHEN** the canary runs, then runs again after a commit deletes a file under `example/`
- **THEN** each run prints `ok fixture test` with the Lagrange commit, the product sees `GATEHOUSE_PATH` as the checkout's `packages`, its working directory is the top of its own repository, the uncommitted file and the deleted file are absent, and `_build` stays

#### Scenario: a change to an in-repo product changes the step's input {#testing/FR-1176/S2}
- **WHEN** a commit changes a file under the product's directory
- **THEN** the canary's stamp names the directory's new tree, not the old one

#### Scenario: a removed package an in-repo product names {#testing/FR-1176/S3}
- **GIVEN** an in-repo product whose `mix.exs` names `gatehouse_openspec`
- **WHEN** the pushed range removes `packages/gatehouse_openspec`
- **THEN** the canary refuses and names the product's `mix.exs` line and the package

#### Scenario: the example product is a blocking canary product {#testing/FR-1176/S4}
- **WHEN** the canary reads Lagrange's own canary file
- **THEN** it names `example` with `examples/gatehouse_phoenix`, blocking, and that product's `mix.exs` takes its gatehouse packages from `GATEHOUSE_PATH`

### Requirement: `testing/FR-1171` - the telemetry rule reads no product configuration

The events that `Lagrange.Observability.Catalog.events/0` lists to the telemetry
source rule SHALL NOT depend on the configured product, so the rule gives its
verdict in a VM where `config :lagrange_kernel, :product` is not set.

#### Scenario: no product is configured {#testing/FR-1171/S1}
- **GIVEN** a VM where `:product` under `:lagrange_kernel` is not set
- **WHEN** `Lagrange.Observability.Catalog.events/0` is called
- **THEN** it returns the platform's hand-written events and the verification event, and raises nothing

### Requirement: `testing/FR-1184` - a prepared worktree has the checkout's asset dependencies

A worktree that `mix gatehouse.lane.new` or the coding loop prepares for gates
SHALL hold `assets/node_modules`. When the source checkout has
`assets/node_modules`, it SHALL be cloned in, copy-on-write where the OS allows.
When it has none and the new tree holds `assets/package-lock.json`, `npm ci`
SHALL run in its `assets`. A missing `npm` or a failed install SHALL be reported
as a note and SHALL NOT fail the preparation.

#### Scenario: cloned from the checkout {#testing/FR-1184/S1}
- **GIVEN** a checkout holding `assets/node_modules`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** the lane's `assets/node_modules` is a directory of its own with the checkout's contents

#### Scenario: installed when the checkout has none {#testing/FR-1184/S2}
- **GIVEN** a checkout without `assets/node_modules` and a tree holding `assets/package-lock.json`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** `npm ci` ran in the lane's `assets`

#### Scenario: no npm {#testing/FR-1184/S3}
- **GIVEN** no `npm` on the path and a tree holding `assets/package-lock.json`
- **WHEN** the worktree is prepared
- **THEN** a note names `assets`, the worktree is created and the preparation goes on

#### Scenario: the loop's worktrees {#testing/FR-1184/S4}
- **GIVEN** a loop checkout holding `assets/node_modules`
- **WHEN** the loop adds a change's worktree
- **THEN** the worktree's `assets/node_modules` is a clone of it

### Requirement: `testing/FR-1191` - `mix gatehouse.passed.record GATE` records a gate's pass for HEAD

`mix gatehouse.passed.record GATE` SHALL record a pass of `GATE` at `HEAD` in
the `_build/GATE.passed` ledger that `mix gatehouse.passed` reads. On a tree
with a tracked file changed it SHALL record nothing, say so and exit 1. A
product whose `prepush` is a plain mix alias ends the alias with
`gatehouse.passed.record prepush`, so the pre-push hook finds the pass.

#### Scenario: a clean tree is recorded and a dirty one is refused {#testing/FR-1191/S1}
- **GIVEN** a repository with one commit
- **WHEN** a tracked file is changed and the task runs, then the change is reverted and the task runs again
- **THEN** the first run exits 1 with no ledger written, and the second records `HEAD`, which `Gatehouse.Gates.passed?/3` reads as passed

### Requirement: `testing/FR-1181` - gate runs on one machine take a slot from one pool

A gate command a project's `mix.exs` wraps with `Gatehouse.GateSlot.alias/2`
SHALL hold one gate slot of the machine before Mix compiles anything for it,
and SHALL release it when the command returns, raises or its process dies,
with nothing left for anyone to kill or clean up. A slot SHALL be a listening
loopback port the command's own process holds, so the kernel frees it with
that process; there SHALL be no daemon. The pool SHALL hold
`GATEHOUSE_GATE_SLOTS` slots when that is a positive integer, and otherwise
the larger of 1 and the smaller of the schedulers over 4 and the free memory
over 6 GiB, read each time a command looks for a slot. A command marked heavy
SHALL take only the pool's first slots, all but one when the pool holds two
or more, so a light command finds a slot no heavy command holds. A command
that finds every slot it may take held SHALL print one line naming its label
and each holder's label, pid and directory, then wait with no time limit and
run once a slot frees. A command started by a holder, or inside a heavy run
(`testing/FR-935`), SHALL run at once and take no slot. The repository's
`mix precommit`, `mix prepush`, `mix test.lanes`, `mix test.affected`, its
lane sets, `mix openspec.check` and `mix gatehouse.handback` SHALL be wrapped;
`mix prepush`, `mix test.lanes` and `mix gatehouse.handback` as heavy.

#### Scenario: a free slot runs at once {#testing/FR-1181/S1}
- **WHEN** a command asks for a slot and one is free
- **THEN** it runs at once, and a command that raises still frees its slot

#### Scenario: a full pool waits and says for whom {#testing/FR-1181/S2}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 1, a holder runs, and a second command asks
- **THEN** the second prints one line naming the holder's label, pid and directory, waits, and runs once the holder is out

#### Scenario: a killed holder frees its slot {#testing/FR-1181/S3}
- **WHEN** the one holder is killed with `SIGKILL` while a command waits
- **THEN** the waiter runs at once, and nothing removed a file or killed a process for it

#### Scenario: a holder's children reuse its slot {#testing/FR-1181/S4}
- **WHEN** a holder of the only slot starts a command that asks for a slot, and a process inside a heavy run asks for one
- **THEN** each runs at once and takes no slot, and a process started by a dead holder waits like any other

#### Scenario: the pool size is configurable and derived {#testing/FR-1181/S5}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 2 and three commands ask, and again with it unset, 0 or not an integer
- **THEN** two run side by side and the third waits, and unset, 0 or not an integer give the larger of 1 and the smaller of schedulers over 4 and free GiB over 6

#### Scenario: a heavy command leaves one slot to light ones {#testing/FR-1181/S6}
- **WHEN** the pool holds 2 slots, one heavy command holds one, and a second heavy and a light command ask
- **THEN** the light command runs at once and the second heavy command waits for the first

#### Scenario: the slot comes before the compile {#testing/FR-1181/S7}
- **WHEN** a project's alias wraps `compile` and every slot is held
- **THEN** the alias prints its wait line and compiles nothing until a slot frees

#### Scenario: the repository's gate commands are wrapped {#testing/FR-1181/S8}
- **WHEN** the root `mix.exs` is read
- **THEN** `precommit`, `prepush`, `test.lanes`, `test.affected`, `test.contracts`, `test.tiers`, `test.live`, `openspec.check` and `gatehouse.handback` call `Gatehouse.GateSlot.alias/2`, and `prepush`, `test.lanes` and `gatehouse.handback` as heavy

### Requirement: `testing/FR-1214` - the base resolves with its source

`Gatehouse.Base.resolve/1` SHALL return the base ref and the source that gave
it, in this order: the `--base` flag, the `GATEHOUSE_BASE` environment
variable, the `base:` setting of `.gatehouse.exs`, `main`. No other
environment variable SHALL decide the base.

#### Scenario: the repository beats a stale variable name {#testing/FR-1214/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"` and the variable `RESHER_BASE_REF=develop`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `main` from `.gatehouse.exs`

#### Scenario: an explicit override wins {#testing/FR-1214/S2}
- **GIVEN** `GATEHOUSE_BASE=release` and `base: "main"`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `release` from the environment

### Requirement: `testing/FR-1215` - a diff gate names its base source

A diff check SHALL print `base: REF (from SOURCE)` once per run, SHALL record
the same in its verdict, and SHALL warn when `GATEHOUSE_BASE` is set and
differs from the setting of `.gatehouse.exs`.

#### Scenario: the source is printed {#testing/FR-1215/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** its output holds `base: main (from .gatehouse.exs)`

#### Scenario: a differing override warns {#testing/FR-1215/S2}
- **GIVEN** `GATEHOUSE_BASE=develop` and `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** a warning names both values

### Requirement: `testing/FR-1216` - hooks read the base from one command

`mix gatehouse.base` SHALL print the resolved ref and its source, and the
plugin's hook scripts SHALL use it where they need a base.

#### Scenario: the command prints the pair {#testing/FR-1216/S1}
- **GIVEN** `base: "main"` in `.gatehouse.exs`
- **WHEN** `mix gatehouse.base` runs
- **THEN** it prints `main` and `.gatehouse.exs`

### Requirement: `testing/FR-1210` - the handback's workstation run takes no heavy slot

When `.gatehouse.exs` names a loop host for handbacks, `mix gatehouse.handback`
SHALL run in the trial-merge worktree only the checks that do not take the
heavy-run slot of `testing/FR-935`, and SHALL NOT take that slot or run the
canary. It SHALL print the heavy tiers it left to the host.

#### Scenario: no slot is taken {#testing/FR-1210/S1}
- **GIVEN** a configured loop host and a committed lane
- **WHEN** `mix gatehouse.handback` runs on the workstation
- **THEN** the heavy-run port stays free throughout the run, the canary does not run, and the output lists the heavy tiers left to the host

#### Scenario: no host configured {#testing/FR-1210/S2}
- **GIVEN** no loop host in `.gatehouse.exs`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it runs the whole prepush gate locally as before

### Requirement: `testing/FR-1211` - the handback's heavy tiers run on the loop host

The handback SHALL start `lagrange-prepush BRANCH SHA` on the configured host
for the merged commit, wait for its exit file, run `mix gatehouse.passed.import
prepush SHA --from TARGET:PATH`, and record the verdict `ok` only when the
local checks and the imported pass both passed. When the host cannot be
reached or does not hold the commit, it SHALL record `pending-heavy` and print
the commands that finish the run.

#### Scenario: both halves pass {#testing/FR-1211/S1}
- **GIVEN** a host seam whose prepush exits 0 and whose pass imports
- **WHEN** the handback runs
- **THEN** the verdict under the merged tree is `ok`

#### Scenario: the host is down {#testing/FR-1211/S2}
- **GIVEN** a host seam that refuses to connect
- **WHEN** the handback runs
- **THEN** the verdict is `pending-heavy` and the output names `lagrange-prepush` and `mix gatehouse.passed.import` with the commit

### Requirement: `testing/FR-1004` — a role's undefined variable fails precommit without a container

`mix host.scenarios render` SHALL render every task and template of each role a Molecule scenario converges, with the vars that scenario gives it, and SHALL run in precommit with no container or VM. A name that is undefined where a task uses it SHALL fail the step, naming the scenario, the file, the line and the name. A task whose `when` is false for the scenario SHALL be skipped. A name a scenario's `lagrange_render_unbound` list names with a reason SHALL be printed and SHALL NOT fail the step.

#### Scenario: a loop variable used outside its loop {#testing/FR-1004/S1}
- **GIVEN** a role whose task outside an `include_tasks` loop uses a name derived from that loop's `loop_var`
- **WHEN** `mix host.scenarios render` runs
- **THEN** it fails naming the scenario, the task file, the line and the undefined name

#### Scenario: a task guarded by a false condition {#testing/FR-1004/S2}
- **GIVEN** a task using an undefined name under a `when` that is false for the scenario's vars
- **WHEN** `mix host.scenarios render` runs
- **THEN** the task is skipped and the step passes

#### Scenario: a registered name {#testing/FR-1004/S3}
- **GIVEN** a task using a name an earlier task in the role sets through `register`
- **WHEN** `mix host.scenarios render` runs
- **THEN** the name renders and the step passes

#### Scenario: a listed name {#testing/FR-1004/S4}
- **GIVEN** a scenario listing a name under `lagrange_render_unbound` with a reason
- **WHEN** a task uses that name undefined
- **THEN** the step passes and prints the name with its reason

### Requirement: `testing/FR-1045` - a package suite in a linked worktree starts from the lock

Before Lagrange's gates run any package's suite in a linked worktree, the
lane preparation SHALL bring the worktree's `deps/` to its `mix.lock`: it
SHALL clone, copy-on-write where the disk allows, each dependency
directory the worktree lacks from the main checkout, then run
`mix deps.get` in the worktree, which fetches what is missing and replaces
what does not match the lock. It SHALL write and honour the stamp of
`testing/FR-1003`, so a worktree whose stamp matches its `mix.lock` runs
no `mix deps.get`. A failed `mix deps.get` SHALL fail the lane and name
the worktree and the dependency `mix` reported.

#### Scenario: the hosting suite in a fresh worktree {#testing/FR-1045/S1}
- **GIVEN** a linked worktree with an empty `deps/` whose main checkout holds `elixir_make`
- **WHEN** the gates run the `lagrange_hosting` lane
- **THEN** `muontrap` compiles and the lane's suite runs, and the output holds no `the dependency is not available`

#### Scenario: deps cloned before a dependency bump {#testing/FR-1045/S2}
- **GIVEN** a linked worktree whose `deps/oban` holds a version older than the one its `mix.lock` names
- **WHEN** the gates run any package lane
- **THEN** `deps/oban` holds the version the lock names before the lane's suite starts

#### Scenario: a matching stamp fetches nothing {#testing/FR-1045/S3}
- **GIVEN** a linked worktree whose stamp holds the hash of its `mix.lock`
- **WHEN** the gates run a package lane
- **THEN** no `mix deps.get` runs

### Requirement: `testing/FR-1109` - one command makes a prepared lane worktree

`mix gatehouse.lane.new NAME [--base REF] [--dir PATH]` SHALL run `git
worktree add -b lane/NAME DIR BASE` (BASE defaults to `origin/main`, DIR to
`<repo>-wt/NAME` beside the main checkout), clone the invoking checkout's
`deps/` and `_build/` into DIR, copy-on-write where the OS allows, run the
once-per-lock preparation of `testing/FR-1003` there, which installs the
githooks, and print DIR. It SHALL refuse, before changing anything, a name
whose branch or directory exists. A failed preparation SHALL keep the
worktree and name it and the failed step.

#### Scenario: a new lane worktree {#testing/FR-1109/S1}
- **WHEN** `mix gatehouse.lane.new one` runs in a checkout holding `deps/` and `_build/`
- **THEN** `lane/one` is checked out at the printed directory, which holds the checkout's `deps/` and `_build/` and the stamp of `testing/FR-1003`, and the preparation ran `mix deps.get` and `mix gatehouse.githooks` there

#### Scenario: an existing branch or directory {#testing/FR-1109/S2}
- **WHEN** the branch `lane/one` or the directory already exists
- **THEN** the command fails naming which, and no branch or directory is created

#### Scenario: a failed preparation {#testing/FR-1109/S3}
- **WHEN** `mix deps.get` fails in the new worktree
- **THEN** the command fails naming the directory and `mix deps.get`, and the worktree remains

### Requirement: `testing/FR-1207` - a failed background gate keeps its output and its shadow build is rebuilt

`gate-worker.sh` SHALL write the whole output of each run to `gate.<key>.log` beside its queue files. A failed verdict SHALL name that file in `log`, and a failure with no parsed finding SHALL name it in its finding. After a failed run it SHALL remove the shadow worktree's `_build/`, so the next run clones the checkout's again.

#### Scenario: a failed run leaves a log and no shadow build {#testing/FR-1207/S1}
- **GIVEN** a gate run that prints several lines and fails
- **WHEN** the worker records its verdict
- **THEN** the verdict's `log` names a file holding every line, the finding names the file, and the shadow worktree holds no `_build/`

### Requirement: `testing/FR-1208` - a light process command takes a gate slot of its own

`Gatehouse.GateSlot.alias/2` and `hold/3` SHALL accept `light: true`, which takes one of two slots (the two ports below the gate pool's) that no other kind of command takes, so a light command never queues behind a gate run holding the whole gate pool. The root `mix.exs` SHALL wrap `openspec.check` as light.

#### Scenario: a light command runs while the gate pool is full {#testing/FR-1208/S1}
- **GIVEN** a gate pool of one slot held by a heavy command
- **WHEN** three light commands ask
- **THEN** two run at once and the third prints the wait line naming the two light holders, then runs when one ends

### Requirement: `testing/FR-1234` - a recorded verdict is judged against the mirror's base

A gate whose verdict is recorded or imported (`prepush`, `green`, a landing)
SHALL use as its base the upstream ref of the resolved base branch, after a
fetch of that remote no older than ten minutes, and SHALL say so in its base
line. It SHALL refuse before its first step, naming both commits and the
command that updates the branch, when the local base branch is behind its
upstream ref. When the fetch fails and the last fetch is older than ten
minutes it SHALL refuse naming the age; a base branch with no upstream SHALL
be used as today, and the base line SHALL say "no mirror".

#### Scenario: a stale local main {#testing/FR-1234/S1}
- **GIVEN** a checkout whose local `main` is `340c3fa6f` and whose `origin/main` after the fetch is `223b30960`, a descendant
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, naming both commits and `git -C ROOT fetch` followed by the fast-forward

#### Scenario: a fresh mirror {#testing/FR-1234/S2}
- **GIVEN** a checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the base line names `origin/main`, its commit and the fetch time, and the steps run

#### Scenario: the remote is unreachable {#testing/FR-1234/S3}
- **GIVEN** a fetch that fails and a last fetch 40 minutes old
- **WHEN** `mix prepush` starts
- **THEN** it refuses naming the 40 minutes and the remote

### Requirement: `testing/FR-1235` - a pass line names its base, scope and count

Every gate's closing line, and the line of each step that judges a set of
items, SHALL name the base commit and its source, the step's scope, and how
many items it judged. A step that judged no item SHALL print "0" and its
reason, not a bare pass.

#### Scenario: the prepush closing line {#testing/FR-1235/S1}
- **GIVEN** a green prepush on base `origin/main` at `223b30960`
- **WHEN** it ends
- **THEN** the closing line names `223b30960`, `origin/main` and the tree, and the `loop.rehearsal` line names scope `all` and 37 changes judged

#### Scenario: nothing judged {#testing/FR-1235/S2}
- **GIVEN** a diff that changes no loop accounting file
- **WHEN** the `loop.rehearsal` step runs
- **THEN** its line says 0 changes judged and that the diff touches no accounting file

### Requirement: `testing/FR-1259` - the shellcheck step takes a script by its shebang as well as its extension

The `shellcheck` step SHALL check a changed file that still exists when its name ends in `.sh`, or when it has no extension and its first line is a shebang naming `sh`, `bash`, `dash` or `ksh`, directly or through `env`. A whole run SHALL check every tracked file that matches the same rule. A file whose shebang names another interpreter SHALL NOT be checked.

#### Scenario: a changed extension-less script is planned {#testing/FR-1259/S1}
- **GIVEN** changed files `bin/tool` (first line `#!/usr/bin/env bash`), `bin/probe` (`#!/bin/sh -eu`), `bin/script` (`#!/usr/bin/env python3`) and `bin/none.py`
- **WHEN** the planner plans `shellcheck`
- **THEN** it runs on `bin/tool` and `bin/probe` only

#### Scenario: a whole run reads the tracked extension-less scripts {#testing/FR-1259/S2}
- **GIVEN** a repository tracking `scripts/run.sh`, `files/lane-gate` (a bash shebang), `files/tool` (a python shebang) and `files/notes.txt`
- **WHEN** the step runs with no file named
- **THEN** shellcheck is given `scripts/run.sh` and `files/lane-gate` and neither of the others

### Requirement: `testing/FR-1260` - the Ansible lint script prints lint output only

`ops/scripts/ansible-lint.sh` SHALL print nothing of the collection install it runs when the install succeeds, so that every line it prints is ansible-lint's. When the install fails the script SHALL print the install output and exit with status 2.

#### Scenario: a fresh install leaves no line behind {#testing/FR-1260/S1}
- **GIVEN** a tree with no installed collections and an install that prints `community.general:10.7.0 was installed successfully`
- **WHEN** the script runs
- **THEN** it exits 0 and its output holds ansible-lint's line and not the install line

#### Scenario: a failed install is shown {#testing/FR-1260/S2}
- **GIVEN** an install that fails with `ERROR: galaxy is down`
- **WHEN** the script runs
- **THEN** it exits 2 and its output holds that line

### Requirement: `gates/FR-026` - the prepush reads the worktree's build first

The prepush step list SHALL begin with a step `worktree_check` that runs `Gatehouse.OpenSpec.Warm.check/1` on the checkout, starts no `mix`, reads no file content, and fails naming each dependency and its fix before any step that compiles starts. The step SHALL fail itself when the check spends more than 1 second of CPU time, the user and system time of the check's own work measured in a child process that runs only the check; the step's red names the wall time too, which is not judged.

#### Scenario: the step is first {#gates/FR-026/S1}
- **GIVEN** the prepush step list
- **WHEN** it is read
- **THEN** its first step is `worktree_check` and it is in class `reads`

#### Scenario: a dangling link ends the run before a compile {#gates/FR-026/S2}
- **GIVEN** a tree whose `_build/test/lib/picosat_elixir/priv` link dangles
- **WHEN** the prepush runs
- **THEN** `worktree_check` is red naming `picosat_elixir` and no step that compiles has started

#### Scenario: a slow check fails itself {#gates/FR-026/S3}
- **GIVEN** a check that spends more than 1 second of CPU time
- **WHEN** the step runs
- **THEN** it is red naming the budget, the CPU time spent and the wall time
- **AND** a check that waits longer than 1 second on the wall clock while spending less than 1 second of CPU time passes

### Requirement: `gates/FR-035` - a step's red names who clears it, and the memory hold's red is a JSON line owned by a person

Each step result SHALL carry an owner, `agent` or `person`, and each
`--json` line SHALL carry it as `owner`. A failed step SHALL be owned by a
person when its declared fix is a person's command, and by the agent
otherwise. The memory hold of `verification/FR-905` SHALL end a step it
holds failed and owned by a person, with the fix `mix gatehouse.memory
--write` and a message naming the peak and the baseline, and `--json` SHALL
print that step's line again after the hold, so the last line a step has
is its verdict.

#### Scenario: the memory hold prints its red {#gates/FR-035/S1}
- **GIVEN** a step `registries` that passes and peaks at 197 MB against a baseline of 17 MB
- **WHEN** `mix gatehouse.run precommit --json` runs
- **THEN** the last JSON line for `registries` has status `failed`, owner `person`, a fix naming `mix gatehouse.memory --write`, and a finding message holding `197 MB` and `17 MB`

#### Scenario: an agent's red {#gates/FR-035/S2}
- **WHEN** a step whose fix is an edit fails
- **THEN** its JSON line has owner `agent`

#### Scenario: a step that declares a person's fix {#gates/FR-035/S3}
- **GIVEN** a step whose declared fix is a person's command `mix x --accept`
- **WHEN** it fails
- **THEN** its JSON line has owner `person`, and the summary's fix column reads "a person runs `mix x --accept`"

### Requirement: `gates/FR-027` - a step over its time budget warns

A `Gatehouse.Step` SHALL take an optional `budget_s`, and
`Gatehouse.Gates.run/2` an optional `budget_s:` for the whole run. When a
step with a budget ends after running longer than its budget, the gate
SHALL print one line `budget: <step> took <seconds> s, over its <budget> s
budget`, and the step's status SHALL stay the one its run gave. When the
steps of a run with a total budget took longer, from the first start to
the last end, the summary SHALL print `budget: <gate> took <seconds> s,
over its <budget> s budget`. A step or run with no budget, or within it,
SHALL print no `budget:` line.

#### Scenario: a slow step warns and keeps its status {#gates/FR-027/S1}
- **GIVEN** a step with `budget_s: 1` whose run passes after 1.5 s
- **WHEN** the gate runs it
- **THEN** the output holds `budget: <step> took 1.5 s, over its 1 s budget` and the step's result is `:ok`

#### Scenario: a step within its budget is silent {#gates/FR-027/S2}
- **GIVEN** a step with `budget_s: 5` whose run passes at once, and a step with no budget that takes 1.5 s
- **WHEN** the gate runs them
- **THEN** the output holds no `budget:` line

#### Scenario: a run over its total budget says so {#gates/FR-027/S3}
- **GIVEN** a run with `budget_s: 1` of two steps of 0.8 s each, one after the other
- **WHEN** the gate reports it
- **THEN** the summary holds a `budget:` line naming the gate, its time and the 1 s budget, and neither step has a `budget:` line

### Requirement: `gates/FR-028` - `mix openspec.check` runs within 30 seconds

`mix openspec.check` SHALL give each of its steps a budget of 5 s and its
run a budget of 30 s (`gates/FR-027`). The steps that read the tree and
write nothing SHALL run side by side. Within one run, the loaded
OpenSpec tree, the tracked file list and the module definitions of the
source directories SHALL each be computed once and shared by every check
that reads them. On `main`, on the
14-CPU development machine at a load average of 30 or more, `mix
openspec.check --all` SHALL finish in 30 s of wall clock or less, the boot
and the compile check of an unchanged build included, with no step over
5 s, and the measurement SHALL be recorded in `docs/agents/measurements.md`.

#### Scenario: every step carries the budget {#gates/FR-028/S1}
- **GIVEN** the steps `Ops.Gates.steps(:openspec_check)` returns
- **WHEN** they are read
- **THEN** each has `budget_s: 5`, the run is given `budget_s: 30`, and every step that runs a `Gatehouse.Check` starts with no step before it to wait on

#### Scenario: shared inputs are read once per run {#gates/FR-028/S2}
- **GIVEN** one memoized run in which `Gatehouse.OpenSpec.SpecRefs` reads the definitions of a fixture tree
- **WHEN** a module file is added to the tree and `Gatehouse.OpenSpec.DependencyMet` then reads the definitions in the same run
- **THEN** both checks see the same definitions, without the added module, and a new run sees it

### Requirement: `gates/FR-029` - a glob ref is matched against the tracked paths

`Gatehouse.OpenSpec.SpecRefs` SHALL resolve a path ref holding `*`, `?` or
`{a,b}` by matching it against the tracked files and their directories
that it read once with `git ls-files`, with the meaning `Path.wildcard/1`
gives the glob, and SHALL read no directory of the work tree to do so. It
SHALL resolve each distinct ref, a baseline row included, once per run.

#### Scenario: a glob matching a tracked file resolves {#gates/FR-029/S1}
- **GIVEN** a fixture tree `<fx>` tracking `<fx>/packages/demo/lib/demo/thing.ex` and specs naming `<fx>/packages/*/lib/**/*.ex` and `<fx>/packages/demo/{lib,test}/`
- **WHEN** `spec refs` runs
- **THEN** neither ref is a finding

#### Scenario: a glob matching only an untracked file names nothing {#gates/FR-029/S2}
- **GIVEN** a fixture tree `<fx>` whose tracked top directory `<fx>/packages/` holds an untracked file `<fx>/packages/demo/tmp/run.log` and a spec naming `<fx>/packages/*/tmp/*.log`
- **WHEN** `spec refs` runs
- **THEN** it reports `<fx>/packages/*/tmp/*.log` as naming nothing in the tree

#### Scenario: a wildcard does not match a dot file {#gates/FR-029/S3}
- **GIVEN** a fixture tree `<fx>` tracking only `<fx>/packages/demo/.formatter.exs` under `<fx>/packages/demo/` and a spec naming `<fx>/packages/demo/*.exs`
- **WHEN** `spec refs` runs
- **THEN** it reports the ref, as `Path.wildcard/1` matches no dot file with `*`

### Requirement: `testing/FR-1295` - the trial merge has the lane's node_modules

`mix gatehouse.handback` SHALL clone into the throwaway worktree of
`testing/FR-1034`, at the same relative path and the same way it clones
`deps`, each `node_modules` directory of the lane's checkout that sits
beside a `package.json` the lane tracks, before it runs the whole-tree
checks. When the lane tracks `assets/package.json`, the directory a
lane's setup installs, and has no `assets/node_modules`, the hand-back
SHALL exit non-zero before the merge with one finding naming `assets`
and saying the lane's setup installs it, and SHALL run no check. A
tracked `package.json` elsewhere without `node_modules` beside it SHALL
be skipped.

#### Scenario: the trial worktree gets node_modules {#testing/FR-1295/S1}
- **GIVEN** a fixture lane that tracks `assets/package.json` and holds `assets/node_modules/x/index.js`, and a whole-tree check that fails when `assets/node_modules` is missing
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the check passes, the trial worktree held `assets/node_modules/x/index.js`, and the lane's `assets/node_modules` is unchanged

#### Scenario: a lane without node_modules is told so up front {#testing/FR-1295/S2}
- **GIVEN** the fixture lane of S1 with no `assets/node_modules`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero with one finding naming `assets` and the lane's setup, no merge is made and no check runs

#### Scenario: a checkout with no package.json is unaffected {#testing/FR-1295/S3}
- **GIVEN** a fixture lane that tracks no `package.json`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it behaves as `testing/FR-1034/S3` states, and the trial worktree holds no `node_modules`

### Requirement: `testing/FR-1344` - an actor's commit is the gate

When `GATEHOUSE_ACTOR` is `agent`, `runner` or `orchestrator`, the
`pre-commit` hook SHALL, after it formats the staged files, run the
`precommit` steps on the staged tree (`git write-tree` of the index the
commit uses) with that actor, through the input keys of `testing/FR-1343`.
It SHALL run them in the checkout when the working tree hash equals the
staged tree, and otherwise in a shadow worktree checked out at the staged
tree, so an unstaged edit never reaches the verdict. It SHALL append the
verdict, keyed by the staged tree, to the verdict record of
`testing/FR-1033`. On a red verdict the hook SHALL refuse the commit and
print each failed step, its first finding, its fix and the path of the
run's log; on a green or warned one the commit SHALL proceed. When the
record already holds a verdict on the staged tree, the hook SHALL use it:
a green one passes the commit and prints `precommit: passed on tree
<short>`, a red one refuses it as above. An `environment` end SHALL refuse
the commit with exit 75 and name the cause, and SHALL record no verdict.
`mix precommit` SHALL remain a run of the same steps on the working tree,
writing the same keys and verdict.

#### Scenario: a red step refuses the commit {#testing/FR-1344/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks whose precommit has a step that fails on `lib/bad.ex`, and `lib/bad.ex` staged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made, the output names the step and `lib/bad.ex`, and the record holds a `failed` verdict on the staged tree

#### Scenario: a green commit records its verdict {#testing/FR-1344/S2}
- **GIVEN** the checkout of S1 with `lib/bad.ex` fixed and staged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the commit is made and the record holds an `ok` verdict on its tree, and `mix gatehouse.lane.push`'s check of HEAD's verdict passes

#### Scenario: a dry run makes the commit cheap {#testing/FR-1344/S3}
- **GIVEN** the checkout of S2 with a further edit, all of it staged, and a green `mix precommit` on that tree
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook prints `precommit: passed on tree <short>` and runs no step

#### Scenario: an unstaged edit does not reach the verdict {#testing/FR-1344/S4}
- **GIVEN** the checkout of S2 with a good edit to `lib/a.ex` staged and a breaking edit to `lib/a.ex` left unstaged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the steps run in a shadow worktree at the staged tree, the commit is made, and the verdict is `ok` on the commit's tree

#### Scenario: a person's commit runs no step {#testing/FR-1344/S5}
- **GIVEN** the checkout of S1
- **WHEN** `git commit` runs with no `GATEHOUSE_ACTOR`
- **THEN** the hook formats the staged files, runs no precommit step and the commit is made

### Requirement: `gates/FR-077` - a heavy run that did not finish is red

A gate run SHALL halt with a non-zero status when it receives SIGTERM. The heavy run client and `mix prepush` SHALL report a run green only when it printed its final step table and recorded a pass for its tree; any other end SHALL be red and SHALL name the run as stopped.

#### Scenario: a stopped run is red {#gates/FR-077/S1}
- **GIVEN** a routed heavy run whose gate receives SIGTERM before its last step
- **WHEN** the run ends
- **THEN** `mix prepush` exits non-zero and names the run as stopped

#### Scenario: an exit 0 without a result is red {#gates/FR-077/S2}
- **GIVEN** a routed heavy run whose transport exits 0 before the step table
- **WHEN** the client reads the end of the run
- **THEN** the run is red and no pass is recorded

### Requirement: `testing/FR-1411` - a pass recorded in one worktree counts in the others of its repository

`mix gatehouse.passed <gate> <commit>` SHALL accept a row for `commit`
found in `_build/<gate>.passed` of any worktree that `git worktree list`
names for this repository, when that row's tree equals the local tree of
`commit` and the local checkout has no tracked change, and SHALL name the
worktree the row came from. A row whose tree differs SHALL NOT count.

#### Scenario: a lane's pass lets the main checkout push {#testing/FR-1411/S1}
- **GIVEN** a clean main checkout at commit C with no row for C, and a lane worktree of the same repository whose record holds `prepush`, C and C's tree
- **WHEN** `mix gatehouse.passed prepush C` runs in the main checkout
- **THEN** it exits 0 naming the lane worktree

#### Scenario: a sibling row of another tree {#testing/FR-1411/S2}
- **GIVEN** the lane's row for C carries a tree other than C's
- **WHEN** `mix gatehouse.passed prepush C` runs in the main checkout
- **THEN** it exits 1 with the refusal of `testing/FR-1111`

### Requirement: `testing/FR-1412` - the preflight builds the static assets a checkout lacks

Before a gate's first step, the preflight SHALL find each project app
whose `mix.exs` defines an `assets.build` alias and whose
`priv/static/assets` is missing or older than the newest file under its
`assets/` directory, and SHALL run `mix assets.build` in that app,
printing one `environment:` line naming the app and that it built. When
an app's `assets/node_modules` is missing, the preflight SHALL run
`npm ci --prefix <dir>` first. When a build or install fails, the
preflight SHALL report the gap with its repair command, as for any
other missing input, and the gate SHALL NOT start.

#### Scenario: a fresh worktree gets its assets built {#testing/FR-1412/S1}
- **GIVEN** a checkout with an app whose `mix.exs` has an `assets.build` alias and no `priv/static/assets`
- **WHEN** the preflight runs
- **THEN** it runs `mix assets.build` in that app, prints a line naming the app, and returns ok

#### Scenario: built assets that are current are left alone {#testing/FR-1412/S2}
- **GIVEN** the app of S1 with `priv/static/assets` newer than every file under `assets/`
- **WHEN** the preflight runs
- **THEN** it builds nothing and prints no line for the app

#### Scenario: a failing build stops the gate {#testing/FR-1412/S3}
- **GIVEN** the app of S1 whose `assets.build` exits 1
- **WHEN** the preflight runs
- **THEN** it returns a gap naming the app and `mix assets.build`, and no step runs
