## ADDED Requirements

### Requirement: `coding-loop/FR-896` - a train runs the cheap checks on its merged tree before its slow steps

When a train's entries are merged, the lander SHALL run the product's `cheap:` list of `.gatehouse.exs` on the merged tree, every check to its end, before the train's rehearsal set, rehearsal and approvals. When a check fails, no rehearsal, approval or prepush of that train SHALL start before `coding-loop/FR-897` has decided.

#### Scenario: a red stops the train before the rehearsal {#coding-loop/FR-896/S1}
- **GIVEN** a train of two entries whose merge fails a `cheap:` check, and step stubs that record the rehearsal, approval and prepush they are asked for
- **WHEN** the lander forms the train
- **THEN** the check's finding is recorded, and none of the three started

#### Scenario: a green train goes on {#coding-loop/FR-896/S2}
- **GIVEN** a train whose `cheap:` list passes
- **WHEN** the lander forms it
- **THEN** the rehearsal set, the rehearsal and the approvals start after the list's last check ended

### Requirement: `coding-loop/FR-897` - a cheap red of a train sends back only the entry that makes it

For a failed check of `coding-loop/FR-896`, the lander SHALL rerun the check on the base alone and then, for each entry, on the train without that entry. A red that the base has SHALL hold no entry. An entry whose absence makes the failed checks pass SHALL be returned with the findings written to its lane's report, and the rest SHALL form the train again. When no absence makes them pass, the lander SHALL hold the train and name every entry whose diff holds a path that a finding names.

#### Scenario: the culprit goes back, the rest land {#coding-loop/FR-897/S1}
- **GIVEN** three entries, the second of which makes a cheap check fail
- **WHEN** the lander forms the train
- **THEN** the second is returned with the finding, and the first and third form a train that goes on

#### Scenario: a red of the base holds no entry {#coding-loop/FR-897/S2}
- **GIVEN** a check that fails on the base as well
- **WHEN** the lander checks the train
- **THEN** the event names the base, and no entry is returned

#### Scenario: two entries together {#coding-loop/FR-897/S3}
- **GIVEN** a check that fails only when entries A and B are both merged
- **WHEN** the lander checks the train
- **THEN** the train is held, and the event names A and B

### Requirement: `coding-loop/FR-915` - a train forms only in a clone with its merge drivers

Before the first merge of a train, the lander SHALL register in its clone each merge driver that `.gitattributes` names and gatehouse ships (`bookkeeping`, `tasks`, `regenerate`), and SHALL form no train, naming the driver, when one is not registered after that.

#### Scenario: rows of two entries merge by key {#coding-loop/FR-915/S1}
- **GIVEN** a clone with no merge driver configured, and two entries that each add a different row at the same place of a file with `merge=bookkeeping`
- **WHEN** the lander forms the train
- **THEN** both rows are in the merged file and neither entry is held for a conflict
