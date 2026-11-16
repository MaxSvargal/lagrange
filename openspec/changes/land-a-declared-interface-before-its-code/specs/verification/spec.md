## ADDED Requirements

### Requirement: `verification/FR-1296` - a contract may declare the interface a change provides

A contract SHALL be able to list under `provides:` entries of a `module:`, an `operation:` of `added`, `modified` or `removed`, and the members it provides: `functions:` and `callbacks:` as `name/arity`, and, for an Ash resource or domain, `code_interface:` as definitions by `name` and `args`; a member of a `modified` entry SHALL carry its own `operation:`. `mix gatehouse.openspec.ash_verify` SHALL grade each entry against the compiled module: a declared member the module lacks SHALL be remaining work, a documented public function, callback or code interface definition of a provided module that no entry declares SHALL be creep, and a malformed entry, a module of a package whose moduledoc tier is neither public nor extension, and a `modified` or `removed` entry for a module the tree lacks SHALL be exit 3. Criterion ids SHALL be derived as `provides:<module>/<kind>:<name>/<arity or args>`.

#### Scenario: a declared function not yet built {#verification/FR-1296/S1}
- **GIVEN** a contract providing `App.Ledger` as `added` with `functions: [post/2, balance/1]`, and a tree whose `App.Ledger` defines `post/2` only
- **WHEN** `ash_verify` runs for the change
- **THEN** it exits 1 and names `provides:App.Ledger/function:balance/1`

#### Scenario: an undeclared export is creep {#verification/FR-1296/S2}
- **GIVEN** the contract of S1 and a tree whose `App.Ledger` defines `post/2`, `balance/1` and a documented `reverse/1`
- **WHEN** `ash_verify` runs for the change
- **THEN** it exits 2 naming `App.Ledger.reverse/1`, and with `reverse/1` marked `@doc false` it exits 0

#### Scenario: a code interface is graded by its arguments {#verification/FR-1296/S3}
- **GIVEN** a contract providing the Ash domain `App.Stock` as `modified` with `code_interface: [{name: receive_goods, args: [document_id], operation: added}]`, and a domain that defines `receive_goods` with `args: [document_id, lines]`
- **WHEN** `ash_verify` runs for the change
- **THEN** it exits 1 naming `provides:App.Stock/code_interface:receive_goods/[document_id]` and the `args` it found

#### Scenario: an unpublished package module {#verification/FR-1296/S4}
- **GIVEN** a contract providing a module of a package whose moduledoc says `tier: :internal`
- **WHEN** `ash_verify` runs for the change
- **THEN** it exits 3 naming the module and its tier

### Requirement: `verification/FR-1297` - only a contract moves the committed interface

A project SHALL commit `openspec/interface.lock`, one row per function, callback and code interface definition that a contract provides, each naming the change that declared it. `mix gatehouse.openspec.interface` SHALL fail when the compiled interface of a module the lock lists differs from its rows, naming each row and the module, and `--write` SHALL rewrite only the rows of modules that the committing change's contract provides. A commit that adds, changes or drops a row of a module its change's contract does not provide, or that carries no change, SHALL fail when `GATEHOUSE_ACTOR` is `agent` and warn otherwise. A module no contract has provided SHALL take no row.

#### Scenario: a parallel lane changes a provided function {#verification/FR-1297/S1}
- **GIVEN** a lock listing `fun App.Ledger.post/2 add-ledger`, and a commit of change `tune-posting`, whose contract provides nothing, that changes `post/2` to `post/3` and rewrites the lock
- **WHEN** the interface step runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it fails naming `App.Ledger.post/2`, `add-ledger` and `tune-posting`, and the same commit by a person passes with that warning

#### Scenario: code and lock disagree {#verification/FR-1297/S2}
- **GIVEN** a lock listing `App.Ledger.post/2` and `App.Ledger.balance/1`, and a tree whose `App.Ledger` no longer defines `balance/1`
- **WHEN** the interface step runs
- **THEN** it fails naming `App.Ledger.balance/1` and the change that declared it

#### Scenario: the declaring change writes its rows {#verification/FR-1297/S3}
- **GIVEN** a commit of `add-ledger`, whose contract provides `App.Ledger`, and a tree that defines both declared functions
- **WHEN** `mix gatehouse.openspec.interface --write` runs and the interface step runs
- **THEN** the lock gains two rows naming `add-ledger`, no other row changes, and the step passes

### Requirement: `verification/FR-1298` - a provided member may land as a stub that names the change building it

A provided function SHALL be able to land with the doc metadata `stub: E`, and a provided Ash action with a description that begins `stub: E`, where E is an open change; a stub that raises SHALL raise a message that begins `stub: E`. For the change that provides it, a stub SHALL count as built. For E, each provided member whose stub names E SHALL be remaining work, and a lock row of a module E's contract does not provide that E's tree changes SHALL be creep. A stub naming a change that is not open SHALL be exit 3 for the change that provides it, and a warning of `mix gatehouse.openspec.status` on the base.

#### Scenario: the interface change is built with stubs {#verification/FR-1298/S1}
- **GIVEN** change `ledger-interface` providing `App.Ledger` with `post/2` and `balance/1`, each `@doc stub: "ledger-postings"`, and open change `ledger-postings`
- **WHEN** `ash_verify` runs for `ledger-interface`, then for `ledger-postings`
- **THEN** the first exits 0, and the second exits 1 naming both functions as stubs

#### Scenario: the implementation replaces the stubs without moving the interface {#verification/FR-1298/S2}
- **GIVEN** `ledger-postings` with both stubs replaced and `post/2` widened to `post/3`
- **WHEN** `ash_verify` runs for `ledger-postings`
- **THEN** it exits 2 naming `App.Ledger.post/2` and the lock row of `ledger-interface`, and with `post/2` kept it exits 0

#### Scenario: a stub names a change that is gone {#verification/FR-1298/S3}
- **GIVEN** a stub `stub: old-change` where `old-change` is archived
- **WHEN** `ash_verify` runs for the providing change and the status check runs on the base
- **THEN** the first exits 3 naming the stub and `old-change`, and the second warns naming both

### Requirement: `verification/FR-1299` - a provided module counts as declared for the dependency, lock and surface checks

A module a contract provides as `added` SHALL be an adder for the dependency finding of `verification/FR-1022` and an anchor for `verification/FR-1293`, and that anchor SHALL have landed once the interface lock lists every member the contract declares for it, whether stubbed or built. A module a contract provides as `modified` or `removed` SHALL take a shape lock on that module in `mix gatehouse.openspec.locks` (`verification/FR-1025`). A function the lock lists SHALL pass the new-export rule of `testing/FR-306`, and `package_surface` SHALL NOT report it as unused while an open change names its module.

#### Scenario: a consumer depends on the interface, not on its implementation {#verification/FR-1299/S1}
- **GIVEN** open changes `ledger-interface` providing `App.Ledger` as `added`, `ledger-postings` depending on it, and `ledger-report` whose tasks name `App.Ledger.balance/1` and whose `depends_on` is empty
- **WHEN** the status check runs, then `--fix`
- **THEN** it reports `ledger-report`, `ledger-interface` and `App.Ledger`, and after `--fix` `ledger-report` depends on `ledger-interface` only

#### Scenario: a landed interface meets the dependency {#verification/FR-1299/S2}
- **GIVEN** `ledger-report` depending on `ledger-interface`, whose rows for `App.Ledger` are all in the lock as stubs, and `ledger-interface` with an open task
- **WHEN** the roadmap is built
- **THEN** the dependency is met

#### Scenario: two changes reshaping one provided module {#verification/FR-1299/S3}
- **GIVEN** open changes A and B, neither reachable from the other, each providing the existing `App.Ledger` as `modified`
- **WHEN** `locks --json` runs
- **THEN** it prints a shape lock on `App.Ledger` for each and one conflict naming A, B and `App.Ledger`

#### Scenario: a provided function with no caller yet {#verification/FR-1299/S4}
- **GIVEN** a package commit of `ledger-interface` adding `App.Ledger.post/2` as a stub, with no caller in library code, and open change `ledger-report` naming `App.Ledger`
- **WHEN** the commit gate and `package_surface` run
- **THEN** the new-export rule passes and `package_surface` reports no `unused:` for `post/2`
