## ADDED Requirements

### Requirement: `verification/FR-1013` — a person's standing rule approves a class of maintenance drafts

`.gatehouse.exs` SHALL accept `approval_rules:`, each rule naming the
paths a change may touch, `max_lines`, `max_files`, the checks its diff
must pass, `per_day` and `mode` (`shadow` or `on`).
`mix gatehouse.openspec.approve --by-rule NAME CHANGE` SHALL approve the
change when the rule covers it, in a commit naming the rule and the
commit that last changed it. No rule SHALL cover a change that holds a
`specs/` folder, a contract or a proposed contract, or whose
`blast_radius` is not `contained`; the command SHALL refuse such a change
naming the reason, whatever the rule says. The status check SHALL refuse
an agent actor's diff that changes `approval_rules:`.

#### Scenario: a covered draft {#verification/FR-1013/S1}
- **GIVEN** a rule `deps` with mode `on` covering `mix.lock` and a steward draft whose tasks touch only `mix.lock`
- **WHEN** the runner approves it with `--by-rule deps`
- **THEN** the change is approved in one commit naming `deps` and the commit that last changed the rule

#### Scenario: a draft with a spec {#verification/FR-1013/S2}
- **GIVEN** a rule whose paths cover everything
- **WHEN** the runner approves by that rule a draft holding a `specs/` folder
- **THEN** the command refuses naming the folder, and the draft stays a draft

#### Scenario: an agent edits a rule {#verification/FR-1013/S3}
- **WHEN** an agent's diff raises a rule's `max_lines`
- **THEN** the status check fails naming the rule, and the same diff passes with `GATEHOUSE_ACTOR` unset

### Requirement: `verification/FR-1014` — a diff is judged against the rule that approved its change

`mix gatehouse.openspec.approve --check-rule NAME --change ID --base REF`
SHALL fail, naming each reason, when the diff against the base touches a
path outside the rule, exceeds its `max_lines` or `max_files`, touches the
principles, `.gatehouse.exs` or a migration, raises a ceiling, lowers the
mutation score of a touched module, or lowers the test count.

#### Scenario: a diff within the rule {#verification/FR-1014/S1}
- **GIVEN** a rule for `test/**` and a diff adding one test that kills a surviving mutant
- **WHEN** the check runs
- **THEN** it passes, and prints the mutation score before and after

#### Scenario: a weaker module {#verification/FR-1014/S2}
- **GIVEN** a diff within the rule's paths and size that deletes an assertion
- **WHEN** the check runs
- **THEN** it fails naming the module whose mutation score fell
