## MODIFIED Requirements

### Requirement: `verification/FR-1008` — a person approves changes in one command

`mix gatehouse.openspec.approve CHANGE...` SHALL set the status of each
named change to approved, written through the product's dialect
(`verification/FR-1024`), after `openspec validate --strict` and the
status check pass for it, and SHALL first print the change's `review.md`
when the change holds one. A change that fails SHALL be named with its
reason and left a draft, and the rest SHALL be approved. `--commit` SHALL
make one commit for the run, naming the person. When the
`openspec: [proposed_contract:]` setting names a path, the command SHALL
move the change's proposed contract to `contract.yaml` in the same
commit. The command SHALL refuse to run when `GATEHOUSE_ACTOR` is
`agent`, and when it is `runner` without `--by-rule`
(`verification/FR-1108`).

#### Scenario: several at once {#verification/FR-1008/S1}
- **GIVEN** three valid drafts
- **WHEN** a person runs `mix gatehouse.openspec.approve` naming them with `--commit`
- **THEN** all three are approved in one commit naming the person

#### Scenario: one bad draft {#verification/FR-1008/S2}
- **GIVEN** two valid drafts and one that `openspec validate --strict` refuses
- **WHEN** a person approves all three
- **THEN** the two are approved, and the third is named with the validator's reason and stays a draft

#### Scenario: an agent {#verification/FR-1008/S3}
- **WHEN** the command runs with `GATEHOUSE_ACTOR=agent`, or with `GATEHOUSE_ACTOR=runner` and no `--by-rule`
- **THEN** it refuses and no metadata changes

#### Scenario: a proposed contract {#verification/FR-1008/S4}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"` and a draft holding one
- **WHEN** a person approves the draft with `--commit`
- **THEN** the approval commit moves it to the change's `contract.yaml` and sets the status

#### Scenario: a review on file {#verification/FR-1008/S5}
- **GIVEN** a draft whose `review.md` holds one finding
- **WHEN** a person approves it
- **THEN** the finding is printed before the change is approved

## ADDED Requirements

### Requirement: `verification/FR-1108` — a person's standing rule approves a class of maintenance drafts

`openspec: [approval_rules:]` in `.gatehouse.exs` SHALL accept rules,
each naming the paths a change may touch, `max_lines`, `max_files`, its
`checks` (any of `tests` and `mutation`, and `behaviour` from
`verification/FR-1023`), `per_day` and `mode` (`shadow` or `on`). A rule
SHALL cover a change only when the change is a maintenance draft
(`verification/FR-1011`) whose tasks name only paths the rule matches.
`mix gatehouse.openspec.approve --by-rule NAME CHANGE --commit`, run as
`runner`, SHALL approve a covered change in a commit whose trailers name
the rule and the author of the commit that last changed it, and SHALL
refuse any other change naming the reason.

#### Scenario: a covered draft {#verification/FR-1108/S1}
- **GIVEN** a rule `deps` in mode `on` covering `mix.lock`, written by a person, and a maintenance draft whose tasks touch only `mix.lock`
- **WHEN** the runner approves it with `--by-rule deps --commit`
- **THEN** the change is approved in one commit whose trailers name `deps` and that person

#### Scenario: a draft with a spec {#verification/FR-1108/S2}
- **GIVEN** a rule whose paths cover everything
- **WHEN** the runner approves by that rule a draft holding a `specs/` folder
- **THEN** the command refuses naming the folder, and the draft stays a draft

#### Scenario: a path outside the rule {#verification/FR-1108/S3}
- **GIVEN** a rule for `test/**` and a maintenance draft whose tasks name `lib/app/price.ex`
- **WHEN** the runner approves it by that rule
- **THEN** the command refuses naming the path

### Requirement: `verification/FR-1109` — a diff is judged against the rule that approved its change

`mix gatehouse.openspec.rule check NAME CHANGE --base REF` SHALL fail,
naming each reason, when the diff against the base touches a path outside
the rule, exceeds its `max_lines` or `max_files`, touches the principles,
`.gatehouse.exs` or a migration, or raises any ceiling (a lowered
ceiling passes); with `tests`, when
the test count fell; with `mutation`, when the mutation score of a
touched module fell, comparing `mix gatehouse.mutate` on a scratch
worktree of the base with the same run on the working tree. The touched
modules of a diff that changes only tests SHALL be the modules the
changed tests reach.

#### Scenario: a diff within the rule {#verification/FR-1109/S1}
- **GIVEN** a rule for `test/**` with `checks: [:tests, :mutation]` and a diff adding one test that kills a surviving mutant
- **WHEN** the check runs
- **THEN** it passes, and prints the score of each module the test reaches before and after

#### Scenario: a weaker module {#verification/FR-1109/S2}
- **GIVEN** a diff within the rule's paths and size that deletes an assertion
- **WHEN** the check runs
- **THEN** it fails naming the module whose mutation score fell
