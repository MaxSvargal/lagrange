## ADDED Requirements

### Requirement: `verification/FR-1277` - a person raises a ceiling through a path the gates recognize

`mix gatehouse.ceiling.raise NAME VALUE --reason TEXT`, run by a person actor, SHALL write the ceiling file of NAME and one commit that changes only that file, with the trailers `Approved-By: person`, `Person:` and `Ceiling-Raise: NAME OLD NEW`, resolved by the same person check as `Gatehouse.OpenSpec.Approve`. The ceiling checks SHALL treat a raise from OLD to a value at most NEW as allowed when a commit of that shape lies between the base and the head, on any branch including `main` and in a detached checkout, and SHALL still fail every other raise. A commit with the trailer that changes any other file, raises by more than NEW, or was not made by a person SHALL NOT make a raise allowed. An `:agent` or `:runner` actor SHALL be refused by the task and nothing written. The path SHALL NOT depend on a change directory.

#### Scenario: a person's raise lands {#verification/FR-1277/S1}
- **GIVEN** a ceiling at 10 and a person who runs the task to raise it to 12
- **WHEN** the ceiling check runs on that commit in a detached checkout of `main`
- **THEN** it does not report a raise

#### Scenario: an agent is refused {#verification/FR-1277/S2}
- **GIVEN** an `:agent` actor
- **WHEN** it runs the task
- **THEN** the task exits 1 naming the actor and no file or commit changes

#### Scenario: a hand-edited raise stays a violation {#verification/FR-1277/S3}
- **GIVEN** an agent's commit that edits the ceiling file from 10 to 12 and carries a copied `Ceiling-Raise` trailer
- **WHEN** the check runs
- **THEN** it reports the raise, because the commit is not a person's

#### Scenario: a trailer does not widen {#verification/FR-1277/S4}
- **GIVEN** a person's commit with the trailer for 12 that also sets the ceiling to 15 and edits a source file
- **WHEN** the check runs
- **THEN** it reports the raise of the ceiling and the extra file

#### Scenario: a falling ceiling needs nothing {#verification/FR-1277/S5}
- **GIVEN** a commit that lowers a ceiling from 10 to 8 by any author
- **WHEN** the check runs
- **THEN** it reports nothing
