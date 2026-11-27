## ADDED Requirements

### Requirement: `testing/FR-1536` - the scenario report keeps each scenario's latest result across runs

`LagrangeTestKit.ScenarioReport` SHALL take a test's scenario ids from every
tag named in `tests: [scenario_tags:]`, default `[:scenario]`, one id per
element of a list value. When `tests: [scenario_results:]` names a file, at
the end of each run the formatter SHALL merge into that file, for each
scenario the run tested, the worst result of the run and its time, and SHALL
keep the entry of each scenario the run did not test. Two runs that end
together SHALL both be merged, losing no entry.

#### Scenario: a partial run keeps the others {#testing/FR-1536/S1}
- **GIVEN** a results file holding A passed and B failed, and a run tagged `criterion: ["B", "C"]` with `scenario_tags: [:criterion]` whose test passes
- **WHEN** the run ends
- **THEN** the file holds A passed, B passed and C passed

#### Scenario: the worst result of a run wins {#testing/FR-1536/S2}
- **GIVEN** two tests of one run tagged with scenario A, one passing and one failing
- **WHEN** the run ends
- **THEN** the file holds A failed

#### Scenario: two lanes merge without loss {#testing/FR-1536/S3}
- **GIVEN** two runs started together on one results file, one testing A and one testing B
- **WHEN** both end
- **THEN** the file holds A and B
