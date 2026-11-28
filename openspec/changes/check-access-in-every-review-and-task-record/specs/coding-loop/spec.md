## ADDED Requirements

### Requirement: `coding-loop/FR-1630` - a review answers an access checklist per touched subject, and a missing answer blocks

The loop reviewer's prompt SHALL list, from the diff against the change's base, each touched subject of five kinds: a policy or access rule added or changed; a `belongs_to` or uuid reference argument added or changed on a create or update of a tenant resource; an optional read argument, or one a preparation, filter or policy reads; an added `authorize?: false` or operator or system actor in a test or lib file; and each SCR the diff or the change's tasks cite, with its status. For each subject, the prompt SHALL ask for one checklist answer: a test refusing an actor the policy refuses, a test refusing another tenant's row as the reference, a case without the argument, no bypass on the action under test, and an SCR whose status is `accepted`. The verdict SHALL answer each subject `met` with the test file and line, `missing`, or `n/a` with a reason. The runner SHALL record one blocking finding for each `missing` answer, each listed subject without an answer, and each cited SCR whose status is not `accepted`, and SHALL handle a `pass` verdict with such a finding as `block`. The `lagrange-reviewer` skill SHALL ask the same five items in a lane review, each missing item a blocking finding.

#### Scenario: a new reference with no other-tenant test blocks a pass {#coding-loop/FR-1630/S1}
- **GIVEN** a diff that adds `belongs_to :work_schedule` to a tenant resource with no test passing another tenant's schedule, and a reviewer that answers `pass` with that subject `missing`
- **WHEN** the runner handles the verdict
- **THEN** it records a blocking finding naming the relation and sends the change to a repair run instead of archiving it

#### Scenario: a subject left unanswered blocks {#coding-loop/FR-1630/S2}
- **GIVEN** a diff that adds a policy, and a `pass` verdict whose checklist has no answer for it
- **WHEN** the runner handles the verdict
- **THEN** it records a blocking finding naming the policy as unanswered

#### Scenario: a superseded SCR blocks without asking {#coding-loop/FR-1630/S3}
- **GIVEN** a task that cites `SCR-017`, whose file reads `Status: superseded`
- **WHEN** the prompt is built and the verdict is handled
- **THEN** the prompt lists `SCR-017` as superseded, and the runner records a blocking finding naming it, whatever the reviewer answered

#### Scenario: an answered checklist passes {#coding-loop/FR-1630/S4}
- **GIVEN** the diff of S1 and a verdict answering the relation `met` with a test file and line, and every other subject `met` or `n/a` with a reason
- **WHEN** the runner handles a `pass` verdict
- **THEN** it archives the change, and the `reviewed` event holds the checklist

### Requirement: `coding-loop/FR-1631` - a task that touches access names an access fault

A task commit, through `mix gatehouse.openspec.task_commit` or the loop's runner, SHALL be refused when its staged files include a lib file of a resource that declares policies, an access section, multitenancy or a tenant attribute, or a policy check module, and a ticked task of the commit has no `Fault-injection:` line holding one of the access-fault words. The default words SHALL be English; a product SHALL extend them under `tasks: [access_faults:]` in `.gatehouse.exs`. The refusal SHALL name the task, the touched file and the words. A task line carrying `{no-access-fault: REASON}` SHALL be exempt, and the runner SHALL list each exempt task with its reason in the reviewer's prompt. A task exempt by `{no-behavior:}` SHALL stay exempt.

#### Scenario: a reference task with no access fault is refused {#coding-loop/FR-1631/S1}
- **GIVEN** a staged diff touching a tenant resource with policies, and a ticked task whose Fault-injection line removes a cycle check only
- **WHEN** the task commit runs
- **THEN** it is refused, naming the task, the resource file and the access-fault words

#### Scenario: an access fault in the line passes {#coding-loop/FR-1631/S2}
- **GIVEN** the same diff and a Fault-injection line that passes another tenant's schedule id
- **WHEN** the task commit runs
- **THEN** it commits

#### Scenario: a product's own words count {#coding-loop/FR-1631/S3}
- **GIVEN** `.gatehouse.exs` with `tasks: [access_faults: ["company B"]]` and a Fault-injection line naming only "company B"
- **WHEN** the task commit runs over the diff of S1
- **THEN** it commits

#### Scenario: an exempt task is named to the reviewer {#coding-loop/FR-1631/S4}
- **GIVEN** a task line with `{no-access-fault: renames a policy description only}`
- **WHEN** the task commits and the change is reviewed
- **THEN** the commit passes and the reviewer's prompt lists the task with its reason under the policy item

### Requirement: `coding-loop/FR-1632` - the reviewer reads the review report of the diff

Before the reviewer's turn, the runner SHALL build the report of `mix gatehouse.review` from the product's `review: [sources:]` against the change's base, under a time bound, and SHALL put it in the reviewer's prompt before the diff, cut at a byte bound with a line naming the cut. A report that fails, raises or passes the time bound SHALL be replaced in the prompt by one line naming what happened, and the review SHALL go on. The `lagrange-reviewer` skill SHALL run the report in a lane review before it reads the diff.

#### Scenario: the report reaches the prompt {#coding-loop/FR-1632/S1}
- **GIVEN** a product whose `review: [sources:]` names `affected` and a change whose diff touches one module
- **WHEN** the runner builds the reviewer's prompt
- **THEN** the prompt holds the report's affected tests for that module before the diff

#### Scenario: a failing report does not stop the review {#coding-loop/FR-1632/S2}
- **GIVEN** a review source that raises
- **WHEN** the runner builds the prompt and runs the reviewer
- **THEN** the prompt holds one line naming the failed source, and the reviewer's turn runs

#### Scenario: a long report is cut {#coding-loop/FR-1632/S3}
- **GIVEN** a report longer than the byte bound
- **WHEN** the prompt is built
- **THEN** the report is cut at the bound with a line naming the cut, and the diff after it keeps its own bound
