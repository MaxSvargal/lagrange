## ADDED Requirements

### Requirement: `verification/FR-12278` - an amendment keeps every key of an approved scenario

Beside the rules of `verification/FR-1212`, the approval of an amended contract SHALL refuse with `approve.narrows`, writing nothing, when an entry of the approved `scenarios:` has a key whose value the proposed entry of the same `id` changes or lacks. The refusal SHALL name the scenario and each such key. A key only the proposed entry has SHALL pass, except `app`.

#### Scenario: a rewritten statement {#verification/FR-12278/S1}
- **GIVEN** an in-progress change whose approved scenario has `what:` and `owner:`, and a proposed contract that keeps its `id`, `test` and `app`, rewrites `what:` and drops `owner:`
- **WHEN** a person approves it again
- **THEN** it is refused with `approve.narrows` naming the scenario, `what:` and `owner:`, and `contract.yaml` and HEAD are as they were

#### Scenario: every key kept {#verification/FR-12278/S2}
- **GIVEN** the same change with a proposed contract that keeps every key and adds a scenario
- **WHEN** a person approves it again
- **THEN** it is approved and `contract.yaml` is the proposed one

### Requirement: `verification/FR-12279` - a proposed tests folder holds a test

When `openspec: [proposed_contract_dir:]` names a path that exists in the change and is a file, or a folder that holds no file, the approval SHALL refuse the change with `approve.proposed_contract` naming the path, writing nothing, whether or not a proposed contract waits.

#### Scenario: an empty folder and a file {#verification/FR-12279/S1}
- **GIVEN** two in-progress changes with a `contract.yaml` and no proposed contract, one with an empty `proposed/contract/`, one where `proposed/contract` is a file
- **WHEN** a person approves each again
- **THEN** each is refused naming `proposed/contract`, and nothing moves

### Requirement: `verification/FR-12280` - an approval commit takes a co-author

`mix gatehouse.openspec.approve` SHALL take `--trailer "Co-Authored-By: VALUE"`, repeatable, and add each to the message of the approval commit after its own trailers. It SHALL refuse with `approve.usage`, before anything is written, a trailer with another key, with no value or of more than one line.

#### Scenario: two co-authors {#verification/FR-12280/S1}
- **GIVEN** a valid draft
- **WHEN** a person approves it with `--commit` and two `--trailer "Co-Authored-By: ..."`
- **THEN** the commit's message holds both lines after `Person:`, and `Approved-By: person` stands

#### Scenario: another key {#verification/FR-12280/S2}
- **GIVEN** a valid draft
- **WHEN** a person approves it with `--trailer "Approved-By: person"`, with the key in lower case, or with a second line in the value
- **THEN** each call is refused, the status stays `draft` and HEAD does not move
