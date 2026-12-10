## MODIFIED Requirements

### Requirement: `testing/FR-1191` - `mix gatehouse.passed.record GATE` records a gate's pass for HEAD

`mix gatehouse.passed.record GATE` SHALL record a pass of `GATE` at `HEAD` in
the `_build/GATE.passed` ledger that `mix gatehouse.passed` reads. On a tree
with a tracked file changed it SHALL record nothing, say so and exit 1. For
`precommit` it SHALL instead record a green `precommit` verdict on the
working tree with every change (`testing/FR-1113`), on a dirty tree too, so
the commit of that tree finds it (`testing/FR-9158`). A product whose
`precommit` or `prepush` is a plain mix alias ends the alias with
`gatehouse.passed.record GATE`, so the pre-push hook finds the pass
(`testing/FR-1190`).

#### Scenario: a clean tree is recorded and a dirty one is refused {#testing/FR-1191/S1}
- **GIVEN** a repository with one commit
- **WHEN** a tracked file is changed and the task runs, then the change is reverted and the task runs again
- **THEN** the first run exits 1 with no ledger written, and the second records `HEAD`, which `Gatehouse.Gates.passed?/3` reads as passed

#### Scenario: a precommit record on a dirty tree stands for its commit {#testing/FR-1191/S2}
- **GIVEN** a repository at commit C with a tracked file changed
- **WHEN** `mix gatehouse.passed.record precommit` runs, the change is committed as D, and `mix gatehouse.passed precommit` runs for D and for C
- **THEN** the record exits 0, D passes, and C, whose tree differs, is refused
