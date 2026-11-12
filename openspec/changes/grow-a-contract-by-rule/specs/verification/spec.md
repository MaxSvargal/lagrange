## ADDED Requirements

### Requirement: `verification/FR-1190` - a change request that only adds what exists is a generic extension

`Gatehouse.OpenSpec.ScrDelta.classify/3` SHALL classify a spec change
request from its change's proposed contract, the approved `contract.yaml`,
the platform's resources and the `resources:` of every change in the
closure of `depends_on`, and return `person-only`, `generic-extension` or
`ordinary`, with its reasons. It SHALL return `person-only` when the delta
removes or reshapes a resource, adds or touches a resource in a set listed
under `openspec: [scr_rules:]` (money, tenant isolation rules, security,
data loss), or the SCR's `## Blast radius` is `critical`. It SHALL return
`generic-extension` when the delta only adds resources and each one is
provided by a platform package or declared by a change in the closure. It
SHALL return `ordinary` otherwise, including when a fact it needs is
missing.

#### Scenario: platform accounts and tenancy {#verification/FR-1190/S1}
- **GIVEN** a change whose proposed contract adds `accounts` and `tenancy` resources the platform provides, outside the person-only sets
- **WHEN** its SCR is classified
- **THEN** the result is `generic-extension` and names each resource with the package or dependency change that provides it

#### Scenario: a dependency already declares it {#verification/FR-1190/S2}
- **GIVEN** an added resource declared in the `resources:` of a change in `depends_on`
- **WHEN** its SCR is classified
- **THEN** the result is `generic-extension` naming that change

#### Scenario: a sensitive or unknown delta stays with the person {#verification/FR-1190/S3}
- **GIVEN** a delta that adds one generic resource and reshapes a billing resource, and another that adds a resource nothing declares
- **WHEN** each SCR is classified
- **THEN** the first is `person-only` and the second is `ordinary`

### Requirement: `verification/FR-1191` - a generic extension is decided by rule and the evidence is in the SCR

A `generic-extension` change request SHALL be addressed to the
orchestrator by `Lagrange.Loop.Inbox.entries/2` and SHALL not appear in
`Gatehouse.OpenSpec.PersonQueue`; `person-only` and `ordinary` requests
SHALL be addressed to the person as today. When the orchestrator accepts
one by rule, the SCR file SHALL hold a `## Delta` section with
`Classification:`, `Rule:` and `Evidence:` lines ahead of a `## Decision`
whose `By:` names the orchestrator and the rule and whose `Rationale:`
gives the reason. `mix openspec.check` SHALL report a rule acceptance with
no `## Delta`, and one whose classification does not re-derive from the
tree as `generic-extension`.

#### Scenario: routed to the orchestrator {#verification/FR-1191/S1}
- **GIVEN** a waiting change request classified `generic-extension`, and one classified `ordinary`
- **WHEN** the inbox entries and the person queue are read
- **THEN** the first is addressed to the orchestrator and absent from the queue, and the second is addressed to the person and listed

#### Scenario: the outcome is written into the SCR {#verification/FR-1191/S2}
- **GIVEN** the orchestrator accepts a `generic-extension` SCR by rule
- **WHEN** the acceptance is written
- **THEN** the file holds `Classification: generic-extension`, the rule, the evidence and a `## Decision` naming the rule

#### Scenario: an unsupported rule acceptance is a finding {#verification/FR-1191/S3}
- **GIVEN** an SCR accepted by rule with no `## Delta`, and another whose delta now re-derives as `person-only`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports both, naming the SCR and the missing or stale part

### Requirement: `verification/FR-1192` - the report counts person stops avoided

`Gatehouse.OpenSpec.Metrics.Outcomes` SHALL count, per change and in
total for the window, the SCRs accepted by rule by classification
(`scr_by_rule`) and the SCRs decided by a person (`scr_to_person`), and
the metrics report SHALL print "person stops avoided" as `scr_by_rule`
beside `scr_to_person`.

#### Scenario: both counts {#verification/FR-1192/S1}
- **GIVEN** a window with two SCRs accepted by rule and one decided by a person
- **WHEN** the report is built
- **THEN** it shows two person stops avoided and one SCR to the person, per change and in total
