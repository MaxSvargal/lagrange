## ADDED Requirements

### Requirement: `testing/FR-1591` - a lane precommit ends when the test lanes holding its changed tests end

With `gates: [precommit_scope: :changed]`, a precommit SHALL put the test files the diff adds or edits, and the tests that reference a changed source file directly, into the first test lanes, and SHALL end with its verdict as soon as those lanes and every static step have ended. The remaining test lanes SHALL be stopped. A red in a changed test lane SHALL end the run red at once. The verdict record SHALL carry `selected_run: N/M`, and a verdict with N below M SHALL NOT count as a prepush pass of the tree. Unset, the precommit SHALL run the whole selection as before.

#### Scenario: the changed tests are green and the rest is left {#testing/FR-1591/S1}
- **GIVEN** a diff that edits one view and its test, a selection of 501 files through the router closure, and `precommit_scope: :changed`
- **WHEN** the precommit runs and the changed test lanes pass
- **THEN** the run ends green before the other lanes end, the record carries `selected_run: 3/501` and the output names the files left to the train

#### Scenario: a red changed test ends the run {#testing/FR-1591/S2}
- **GIVEN** the setting of S1 and a changed test that fails
- **WHEN** the precommit runs
- **THEN** the run ends red at the failure and the other lanes are stopped

#### Scenario: a narrowed verdict is not a prepush pass {#testing/FR-1591/S3}
- **GIVEN** a green record with `selected_run: 3/501`
- **WHEN** the lander asks whether the tree has a prepush pass
- **THEN** the answer is no

#### Scenario: unset runs the whole selection {#testing/FR-1591/S4}
- **GIVEN** no `precommit_scope`
- **WHEN** the precommit runs
- **THEN** every selected test lane is waited for
