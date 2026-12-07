## ADDED Requirements

### Requirement: `coding-loop/FR-2153` - the coder's blocked note names its step

The closing note's `blocked` object SHALL take an optional `step`, `build` or `check`, and the coder's prompt SHALL say to set `check` when the task's code is done in the checkout and only its check needs another place. The runner SHALL append `; step: STEP` inside the ask's evidence parentheses when the note sets it, and the `verdict` event SHALL carry it as `blocked_step`. A note without `step` SHALL park with the ask of `coding-loop/FR-779` unchanged.

#### Scenario: a check-only note carries its step {#coding-loop/FR-2153/S1}
- **GIVEN** a note of kind `missing_machine`, text "the smoke run needs the gw2 sandbox", evidence "no sandbox host in this checkout", step `check`
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 2.1: missing_machine: the smoke run needs the gw2 sandbox (evidence: no sandbox host in this checkout; step: check)`

#### Scenario: a note without a step is unchanged {#coding-loop/FR-2153/S2}
- **GIVEN** a note of kind `needs_person` with no `step`
- **WHEN** the runner judges the turn
- **THEN** the ask has no `step:` and the `verdict` event's `blocked_step` is absent

### Requirement: `coding-loop/FR-2154` - the steward answers a check-only ask with a standing answer

A steward rule `deferred_check` SHALL answer an open ask of kind `needs_person` or `missing_machine` that carries `step: check` with its policy entry's `answer` text, recorded as decided by the entry's `given_by` person with the surface `standing:ENTRY`. It SHALL NOT answer when the ask carries no `step: check`, when the note names an `on`, when the steward's fixed deny list denies the run's change, or when the ask's text or evidence holds a production, money, tenant or security word of that list. A `deferred_check` entry without `given_by` SHALL be a policy error.

#### Scenario: a check-only ask is answered in the person's name {#coding-loop/FR-2154/S1}
- **GIVEN** a live `deferred_check` entry with `given_by: "owner"` and an ask with `missing_machine` and `step: check`
- **WHEN** the steward passes
- **THEN** the ask is decided with the entry's answer, decided by `owner`, surface `standing:ENTRY`

#### Scenario: code that belongs in another repository stays with the person {#coding-loop/FR-2154/S2}
- **GIVEN** an ask of kind `needs_person` with `step: build`, text "the functions belong in the Lagrange kit"
- **WHEN** the steward passes
- **THEN** the ask stays open and addressed to the person

#### Scenario: a production check stays with the person {#coding-loop/FR-2154/S3}
- **GIVEN** an ask with `step: check` whose text is "verify on production after deploy"
- **WHEN** the steward passes
- **THEN** the ask stays open and addressed to the person

#### Scenario: an entry without a person is refused {#coding-loop/FR-2154/S4}
- **GIVEN** a policy whose `deferred_check` entry has no `given_by`
- **WHEN** the policy is read
- **THEN** it is an error naming the entry and the steward allows nothing
