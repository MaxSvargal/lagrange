## ADDED Requirements

### Requirement: `coding-loop/FR-805` - the base is merged by the mirror ref the loop tracks

When the loop brings the base into a run branch, at a task start and on an answer, it SHALL resolve the base name to a ref in this order: `origin/NAME`, `server/NAME`, then the local branch NAME, taking the first that names a commit after the fetch. It SHALL fetch, test ancestry, merge and record the `base_merged` event by that ref. A checkout with no local branch NAME SHALL merge the mirror ref exactly as a checkout that has one.

#### Scenario: a checkout with only the mirror ref gets the base {#coding-loop/FR-805/S1}
- **GIVEN** a checkout with `origin/main` two commits ahead of a run branch and no local `main`
- **WHEN** an answer asks to bring main into the branch
- **THEN** the branch holds `origin/main`, and `base_merged` records base `origin/main` and its commit

#### Scenario: a local branch still works {#coding-loop/FR-805/S2}
- **GIVEN** a checkout with a local `main` and no remote named `origin` or `server`
- **WHEN** the base is brought in
- **THEN** the local `main` is merged as before

### Requirement: `coding-loop/FR-806` - a base that cannot be resolved is reported

When no candidate ref of `coding-loop/FR-805` names a commit, the loop SHALL NOT start the task or resume the coder. It SHALL record `base_unresolved` with the base and the refs tried, and park the run with the ask `the base BASE cannot be resolved (tried REFS)`.

#### Scenario: no ref resolves {#coding-loop/FR-806/S1}
- **GIVEN** a checkout with no `origin/main`, no `server/main` and no local `main`
- **WHEN** a task starts
- **THEN** the run is parked with the ask naming `main` and the three refs, one `base_unresolved` event is recorded, and the coder is not started

#### Scenario: an answer does not go on {#coding-loop/FR-806/S2}
- **GIVEN** the same checkout and a decided answer "bring main into the branch"
- **WHEN** the answer is delivered
- **THEN** the run parks again with the same ask and no coder turn is spent
