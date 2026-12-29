## ADDED Requirements

### Requirement: `landing/FR-008` - a hotfix lands in minutes from any shell

`mix gatehouse.hotfix.land` SHALL run in the `test` environment, itself and
every `mix` it starts, unless `MIX_ENV` names another. It SHALL run no test
unless `--run-tests` (the tests the diff reaches) or `--tests FILE,...` asks,
and `--skip-tests` with either SHALL be a usage error. Before the fast-forward
push it SHALL run `mix gatehouse.openspec.tree_check` on the head when the
project has that task, and a red check SHALL push nothing and exit 15.

#### Scenario: a product whose gate code names a test-only module {#landing/FR-008/S1}
- **GIVEN** a product whose `lib/` gate module calls a module only `test/support` defines, on a hotfix branch
- **WHEN** `mix gatehouse.hotfix.land` runs from a shell with no `MIX_ENV`
- **THEN** the compile step is green, no test runs, and the remote's `main` is the branch head

#### Scenario: the default plan {#landing/FR-008/S2}
- **GIVEN** no flag
- **WHEN** the landing plans its steps
- **THEN** it skips the tests step and runs the tree check before the push
- **AND** `--run-tests` adds the tests step, and `--skip-tests --run-tests` is a usage error
