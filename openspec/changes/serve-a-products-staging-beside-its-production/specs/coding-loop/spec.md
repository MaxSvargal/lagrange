## ADDED Requirements

### Requirement: `coding-loop/FR-308` - the loop deploys its stable base to a named instance

When the product's loop config sets `staging: [host:, instance:]`, the deploy of `coding-loop/FR-045` SHALL run `mix host.deploy --host HOST --instance INSTANCE --json`; a refusal by `deployment/FR-337` of a `production` row SHALL fail that deploy and set the staging hold of `coding-loop/FR-046`. Without `instance:` it SHALL run as `coding-loop/FR-045` states.

#### Scenario: the loop deploys to the staging row {#coding-loop/FR-308/S1}
- **GIVEN** `staging: [host: :m1, instance: "axonnstage"]` and a stable base head H
- **WHEN** the watch deploys H
- **THEN** the command it runs is `mix host.deploy --host m1 --instance axonnstage --json`

#### Scenario: the loop never targets a production row {#coding-loop/FR-308/S2}
- **GIVEN** `staging: [host: :m1, instance: "axonn"]`, and `axonn`'s row sets `environment: production`
- **WHEN** the watch deploys a stable base head
- **THEN** the deploy is refused naming `axonn` and `mix host.promote`, nothing is pushed, and staging deploys are held
