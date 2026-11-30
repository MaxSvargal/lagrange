## ADDED Requirements

### Requirement: `testing/FR-1636` - a product's retired test helpers only fall

`Gatehouse.Tests.SuiteChecks` SHALL run a check `:retired` over the test
files outside `test/support`, for each entry of `tests: [retired_helpers:]`
whose row in `retired_helpers.ceiling` is not commented out. It SHALL be a
finding when a helper's calls exceed its row; when a test file the diff
adds or changes holds more calls of the helper than the same file on the
base, naming the helper, the file, the line and the replacement, whatever
the tree's count; and when a row rose above the base's row without a
`# change:` suffix. A row above the count SHALL be reported with the value
to write, without failing.

#### Scenario: a new file calls a retired helper {#testing/FR-1636/S1}
- **GIVEN** an active row `with_app_env:navigation_areas` with matcher `{:call, :with_app_env, first: :navigation_areas}`
- **WHEN** a new test file calls `with_app_env(context, :navigation_areas, [])`
- **THEN** the check finds that file and line, the key and the replacement

#### Scenario: moving a call between files is still caught {#testing/FR-1636/S2}
- **GIVEN** an active row `tenant_isolation_test` held at the tree's count
- **WHEN** the diff removes one call from file A and adds one to file B
- **THEN** the check finds file B and no finding names file A

#### Scenario: a row that waits is not checked {#testing/FR-1636/S3}
- **GIVEN** the row `# waits: 207 task 4.2 ConnCase.sign_in 244`
- **WHEN** a new test file calls `sign_in(conn, user)`
- **THEN** the check finds nothing

#### Scenario: a raised row needs a change {#testing/FR-1636/S4}
- **GIVEN** the base's row `tenant_isolation_test 24`
- **WHEN** the row reads `tenant_isolation_test 25` with no `# change:` suffix
- **THEN** the check finds the row raised from 24 to 25
