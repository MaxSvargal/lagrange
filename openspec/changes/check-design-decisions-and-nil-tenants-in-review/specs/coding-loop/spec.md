## ADDED Requirements

### Requirement: `coding-loop/FR-2178` - a review holds the diff against the design and refuses a nil tenant

The loop reviewer's prompt SHALL name the change's `design.md` among what was approved. Beside the subjects of `coding-loop/FR-1630`, the prompt SHALL list as subjects each design decision (`D` and a number) that a task covered by the diff cites, and each struct field, attribute or argument the diff adds or changes whose name is in `openspec: [tenant_fields:]` (default `["tenant_id"]`). The verdict SHALL answer a decision `met` with a file and line, `scr` naming an SCR of the change whose status is `accepted`, or `departed`, and a tenant field `met` with a test that refuses `nil` for it, or `missing`. The runner SHALL record one blocking finding for each `departed` or `missing` answer, each listed subject without an answer, and each `scr` answer naming an SCR that is not `accepted`, and SHALL handle a `pass` verdict with such a finding as `block`. The `lagrange-reviewer` skill SHALL ask the same two items in a lane review, each a blocking finding when missing.

#### Scenario: a departure from a cited decision blocks a pass {#coding-loop/FR-2178/S1}
- **GIVEN** a change whose task 1.1 cites D1, a diff covered by 1.1, and a `pass` verdict that answers D1 `departed`
- **WHEN** the runner handles the verdict
- **THEN** the prompt named `design.md` and listed D1, and the runner records a blocking finding naming D1 and sends the change to a repair run

#### Scenario: a tenant field without a nil test blocks {#coding-loop/FR-2178/S2}
- **GIVEN** a diff that adds a `tenant_id` field to a struct, and a `pass` verdict with no answer for it
- **WHEN** the runner handles the verdict
- **THEN** the runner records a blocking finding naming the field as unanswered

#### Scenario: answered subjects pass {#coding-loop/FR-2178/S3}
- **GIVEN** the diffs of S1 and S2 and a verdict answering D1 `scr` naming an accepted SCR and the field `met` with a test file and line
- **WHEN** the runner handles a `pass` verdict
- **THEN** it archives the change, and the `reviewed` event holds both answers
