## ADDED Requirements

### Requirement: `coding-loop/FR-807` - the brief tells the coder whether the change has a contract

The handoff the loop builds for a coder SHALL state whether the change has a contract: `Contract: none (skip_specs)` when the change's metadata has `skip_specs: true` and no `contract.yaml`, `Contract: none` for any other change with no `contract.yaml`, and `Contract: present` otherwise. It SHALL add `Resources: none` when the change has no contract or its contract declares no resources.

#### Scenario: a skip_specs change {#coding-loop/FR-807/S1}
- **GIVEN** a change with `skip_specs: true` and no `contract.yaml`
- **WHEN** the handoff is built
- **THEN** it holds the lines `Contract: none (skip_specs)` and `Resources: none`

#### Scenario: a change with a contract {#coding-loop/FR-807/S2}
- **GIVEN** a change with a `contract.yaml` that declares one resource
- **WHEN** the handoff is built
- **THEN** it holds `Contract: present` and no `Resources: none` line

### Requirement: `coding-loop/FR-808` - a change with no contract never asks for a contract approval

When a change has no contract and no resources, the ask check SHALL refuse a coder's ask that requests a contract approval, reapproval or amendment as malformed. It SHALL NOT park the run or open an orchestrator item. It SHALL send the run back to the coder with the reason `this change has no contract and no resources; there is nothing to approve`, and record `ask_refused` with the ask text. A change that has a contract SHALL be unaffected.

#### Scenario: a reapproval ask on a contractless change {#coding-loop/FR-808/S1}
- **GIVEN** change 217 with `skip_specs: true` and no contract, and a coder ask "request orchestrator contract reapproval of contract.yaml"
- **WHEN** the ask is checked
- **THEN** it is refused with the reason, `ask_refused` is recorded, no item is opened and the run goes back to the coder

#### Scenario: the same ask on a change with a contract {#coding-loop/FR-808/S2}
- **GIVEN** a change with a `contract.yaml`
- **WHEN** the coder asks for its reapproval in a `blocked` of an escalation kind
- **THEN** the run parks and an orchestrator item is opened as before

#### Scenario: a passing mention is not refused {#coding-loop/FR-808/S3}
- **GIVEN** a contractless change and a `blocked` of an escalation kind reading "task 1.1 missing", which mentions the word contract only in passing
- **WHEN** the ask is checked
- **THEN** the run parks as before
