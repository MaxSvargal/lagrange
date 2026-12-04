## ADDED Requirements

### Requirement: `coding-loop/FR-2023` - every landing hold expires

Every hold on a landing queue (a red base, a fix the queue waits for, a person's pause) SHALL carry its cause, who set
it, when and when it expires: 60 minutes after it was set unless the person's pause names another expiry. At expiry
the queue SHALL drop the hold with a `HOLD-EXPIRED` event naming the cause, form its next batch on the base as it is,
and land each entry whose check shows no failing test the base does not also fail. The hold's cause SHALL stay open as
a repair task. A hold set without an expiry SHALL get the default one.

#### Scenario: a hold on a red base expires and green entries land {#coding-loop/FR-2023/S1}
- **GIVEN** a queue held at 10:00 on a red base whose test `t1` fails, with entries `a` and `b` queued, and `a`'s check failing only `t1`
- **WHEN** the queue ticks at 11:01
- **THEN** it records `HOLD-EXPIRED` for the red base, lands `a`, and keeps a repair task for `t1`

#### Scenario: an entry that adds a failure does not land on the red base {#coding-loop/FR-2023/S2}
- **GIVEN** the queue of S1 at 11:01, and `b`'s check failing `t1` and `t2`
- **WHEN** the batch's check ends
- **THEN** `b` does not land and is returned with `t2` as its own failure

#### Scenario: a hold set without an expiry gets the default {#coding-loop/FR-2023/S3}
- **GIVEN** a queue
- **WHEN** a hold is set with no expiry
- **THEN** the hold is recorded with the expiry 60 minutes ahead and the event names it

### Requirement: `coding-loop/FR-2024` - a red check becomes a fix task and holds no one

When a batch's check is red, the queue SHALL map each failing test to the entries whose diff touches the test's file or
a module the test file names. An entry that is the only candidate of a failure SHALL leave the batch with a repair
task carrying the failure for the next free slot (`coding-loop/FR-557`), and the rest of the batch SHALL be checked
again at once. Only a failure with several or no candidates SHALL split the batch by halves, once per failure. A
failure with no candidate that the base also fails SHALL open a repair task on the base and hold no entry. A check log
that shows the check host's test database failing SHALL be no verdict and run again, whatever test failures it also
prints.

#### Scenario: the culprit leaves by its paths {#coding-loop/FR-2024/S1}
- **GIVEN** a batch of 17 entries whose check fails `test/x/keep_admin_test.exs`, and only entry `e7`'s diff touches `lib/x/keep_admin.ex`, which that test names
- **WHEN** the check ends
- **THEN** `e7` leaves the batch with a repair task naming the failure, the other 16 are checked again at once, and no halved batch is formed

#### Scenario: a base failure holds no entry {#coding-loop/FR-2024/S2}
- **GIVEN** a batch whose only failing test is touched by no entry and fails on the base too
- **WHEN** the check ends
- **THEN** a repair task on the base names the test, and the batch's entries land

#### Scenario: a dying test database is no verdict {#coding-loop/FR-2024/S3}
- **GIVEN** a check log with `the test server lagrange-test-pg did not accept connections within 60 s` and two failing tests
- **WHEN** the queue reads the verdict
- **THEN** it records no verdict, runs the check again, and returns no entry

### Requirement: `coding-loop/FR-2025` - the landing fixes a mechanical red itself

Before a batch's check, the landing SHALL run the product's formatter on the files the merge tree changes against the
base and, when it changes any, commit the result on the batch branch. A file the formatter cannot format SHALL stay a
red of the entry that changed it.

#### Scenario: an unformatted file does not sink the batch {#coding-loop/FR-2025/S1}
- **GIVEN** a batch of 17 entries, one of which adds an unformatted test file
- **WHEN** the landing runs
- **THEN** the batch branch has a commit formatting that file before the check, and the check's format step is green

#### Scenario: a file that does not parse stays the entry's red {#coding-loop/FR-2025/S2}
- **GIVEN** a batch with an entry whose file has a syntax error
- **WHEN** the landing runs
- **THEN** no format commit is made for that file and the entry is returned with the formatter's error
