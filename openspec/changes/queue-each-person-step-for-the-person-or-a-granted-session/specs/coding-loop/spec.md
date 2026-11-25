## ADDED Requirements

### Requirement: `coding-loop/FR-913` - the steward routes each pending person item to the person or a granted session and never clears it

Under a grant of kind `person_route` (`coding-loop/FR-904`), each steward pass SHALL read the pending person items that `mix gatehouse.needs_person` lists on the base and the lane branches and SHALL open one item per branch and person file, addressed to the person, naming the file, its `Recommended:` line and its branch; when a grant `to: orchestrator` lists `person_clear` for the item's repository, the item SHALL also name that grant. A person file whose manifest carries `Expect-Tip: SHA` SHALL be marked stale when its branch's tip is not SHA, and the item SHALL then ask the lane for refreshed patches. A lane report that names an `accept.sh` outside a `person/` directory SHALL open one item for the orchestrator naming the lane and the path. The steward SHALL NOT run a person file's command, apply its patch or write a commit carrying `Approved-By: person`.

#### Scenario: a pending person file becomes one item naming the grant {#coding-loop/FR-913/S1}
- **GIVEN** a grant covering `person_route`, a grant `13` `to: orchestrator` listing `person_clear` for `lagrange`, and a lane branch with one pending person file
- **WHEN** the steward pass runs twice
- **THEN** one person item names the file, its branch and grant `13`, and the second pass opens no second item

#### Scenario: a moved tip marks the item stale {#coding-loop/FR-913/S2}
- **GIVEN** the person file of S1 with `Expect-Tip: A` and a branch whose tip is now B
- **WHEN** the steward pass runs
- **THEN** the item is marked stale and asks for refreshed patches, and no command of the file has run

#### Scenario: the steward writes no person commit {#coding-loop/FR-913/S3}
- **GIVEN** any pending person file and every grant the policy can hold for the steward
- **WHEN** the steward pass runs
- **THEN** the branch gains no commit, and the recording command runner sees no call naming the file's command or patch

### Requirement: `coding-loop/FR-914` - a cleared person item moves its branch on

When the branch of an open person item gains the commit that answers its file, as `verification/FR-1119` reads an answer, the steward SHALL close the item and, under a grant of kind `queue`, put the branch on the landing intake again. An item open past its manifest's `Due:` SHALL be named in the steward's daily digest with its age. `mix lagrange.loop steward --person` SHALL list the open items with branch, file, grant, age and stale mark.

#### Scenario: a person commit closes the item and requeues the branch {#coding-loop/FR-914/S1}
- **GIVEN** an open item for a file on `lane/a`, a grant covering `queue`, and first a commit with no `Approved-By:` trailer, then a commit on `lane/a` with `Approved-By: person` answering the file
- **WHEN** the steward pass runs
- **THEN** after the first commit the item stays open and nothing is queued, and after the second the item is closed and `lane/a` is put on the landing intake once

#### Scenario: an overdue item reaches the digest {#coding-loop/FR-914/S2}
- **GIVEN** an open item whose manifest says `Due: 2026-11-26` and a clock at 2026-11-27
- **WHEN** the daily digest is written
- **THEN** it names the item with an age of one day past due

#### Scenario: the listing shows grant, age and stale mark {#coding-loop/FR-914/S3}
- **GIVEN** two open items, one stale, one naming grant `13`
- **WHEN** `steward --person` runs
- **THEN** it prints both with branch, file and age, the stale mark on the first and grant `13` on the second
