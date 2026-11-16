## ADDED Requirements

### Requirement: `verification/FR-1190` - a change request that only adds what exists is a generic extension

New: no mechanism reads what an SCR changes (`scr.ex` reads only its
status and `Covers:`). `Gatehouse.OpenSpec.ScrDelta.classify/3` SHALL
classify a spec change request from its change's proposed contract, the
approved `contract.yaml`, the platform's resources and the `resources:` of
every change in the closure of `depends_on`, and return `person-only`,
`generic-extension` or `ordinary`, with reasons. It SHALL return
`person-only` when the SCR's `Blast-radius` is `critical`
(`verification/FR-1120`), or the delta removes or reshapes a resource, or
adds or touches one in a set the rule lists (money, tenant isolation
rules, security, data loss). It SHALL return `generic-extension` when the
delta only adds resources and each is provided by a platform package or
declared by a change in the closure, and `ordinary` otherwise, including
when a fact it needs is missing.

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

### Requirement: `verification/FR-1191` - a generic extension is decided by a standing rule and the evidence is in the SCR

Extends `verification/FR-1108` (the rule table and its `shadow` and `on`
modes), `verification/FR-1121` (an SCR's `## Decision`) and
`verification/FR-1008` (`Escalation`). An `openspec: [approval_rules:]`
entry with `covers: scr` SHALL let the orchestrator accept a
`generic-extension` SCR; a `person-only` or `ordinary` SCR SHALL never be
covered. A `generic-extension` request SHALL be addressed to the
orchestrator by `Lagrange.Loop.Inbox.entries/2` and absent from
`Gatehouse.OpenSpec.PersonQueue` once a rule in mode `on` covers it; in
`shadow` it stays with the person and the digest says it would be accepted.
The acceptance SHALL add a `## Delta` section (`Classification:`, `Rule:`,
`Evidence:`) ahead of a `## Decision` whose `By:` names the rule, and its
commit SHALL carry `Approved-By: orchestrator` and `Approval-Rule:
scr/generic-extension`. `mix openspec.check` SHALL report a rule
acceptance with no `## Delta`, or whose class no longer re-derives as
`generic-extension`. `Escalation.reasons/3` SHALL not list a widened
contract that an accepted `generic-extension` SCR covers.

#### Scenario: routed by class {#verification/FR-1191/S1}
- **GIVEN** a rule in mode `on`, a waiting change request classified `generic-extension`, and one classified `ordinary`
- **WHEN** the inbox entries and the person queue are read
- **THEN** the first is addressed to the orchestrator and absent from the queue, and the second is addressed to the person and listed

#### Scenario: the outcome is written into the SCR and the commit {#verification/FR-1191/S2}
- **GIVEN** the orchestrator accepts a `generic-extension` SCR under a rule
- **WHEN** the acceptance is written and committed
- **THEN** the file holds the class, the rule and the evidence ahead of a `## Decision` naming the rule, and the commit trailers are `Approved-By: orchestrator` and `Approval-Rule: scr/generic-extension`

#### Scenario: an unsupported rule acceptance is a finding {#verification/FR-1191/S3}
- **GIVEN** an SCR accepted by rule with no `## Delta`, and another whose delta now re-derives as `person-only`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports both, naming the SCR and the missing or stale part

### Requirement: `verification/FR-1192` - the report counts person stops avoided

Extends the SCR rework count of `Gatehouse.OpenSpec.Metrics.Outcomes`
(`outcomes.ex:112-123`). It SHALL count, per change and in total for the
window, the SCRs accepted by rule by class (`scr_by_rule`) and the SCRs
decided by a person (`scr_to_person`), and the metrics report SHALL print
"person stops avoided" as `scr_by_rule` beside `scr_to_person`.

#### Scenario: both counts {#verification/FR-1192/S1}
- **GIVEN** a window with two SCRs accepted by rule and one decided by a person
- **WHEN** the report is built
- **THEN** it shows two person stops avoided and one SCR to the person, per change and in total
