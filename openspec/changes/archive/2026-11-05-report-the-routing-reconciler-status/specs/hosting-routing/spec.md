## ADDED Requirements

### Requirement: `routing/FR-061` — the reconciler's last pass can be read without waiting for one

The platform SHALL answer, without starting or waiting for a pass, whether the reconciler's last finished pass wrote the route set, when it finished, and when the current run of failed passes began. A node that runs no reconciler SHALL answer that it has none, and the question SHALL NOT raise or exit.

#### Scenario: failures keep the time they began {#routing/FR-061/S1}

- **WHEN** two passes in a row fail
- **THEN** the answer names the second pass's failure and its finish time
- **AND** the failures began when the first pass finished

#### Scenario: a pass that succeeds ends the run of failures {#routing/FR-061/S2}

- **WHEN** a pass succeeds after a failed one
- **THEN** the answer names a successful pass and no time at which failures began

#### Scenario: no reconciler on the node {#routing/FR-061/S3}

- **WHEN** a caller asks on a node where no reconciler runs
- **THEN** the answer is that there is no reconciler
