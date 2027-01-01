## MODIFIED Requirements

### Requirement: `testing/FR-12282` - a started run counts at what it grows to

The room `Gatehouse.HeavyRun.Room` finds in the slice a kind's work runs in SHALL be less by the growth its units still
owe. For each `lagrange-loop-`, `lagrange-answer-`, `lane-` and `lagrange-lane-gate-` service that holds anonymous
memory the shortfall is what it holds less than the median of its kind. Loops and answers SHALL be one kind, whose median counts as the
cost of a `turn` at least, and a new `turn` SHALL need that much room. A kind SHALL owe its largest shortfalls, one more
of them than it has units that hold that memory, or all its shortfalls less the reserve of the slice, whichever is more.
A loop or an answer that waits SHALL have no shortfall: its unit runs one `beam.smp`, a `sleep` that
polls, and beside them only `erl_child_setup`, `inet_gethost`, `bash`, `sh`, `flock`, `ssh` and `tee`. One without the
`sleep`, with any other process, or with processes that do not read, SHALL be counted as one that runs a turn. Any other unit SHALL owe nothing. A refusal SHALL name
the MB still due.

#### Scenario: a loop, an answer, a lane and a seat are counted alike {#testing/FR-12282/S1}
- **GIVEN** a slice with one loop of 100 MB; or a loop and an answer of 4000 MB and an answer of 100 MB; or five answers of 15656, 1826, 2001, 2261 and 907 MB with a loop of 1620 MB; or lanes of 42, 1211 and 1607 MB with an ended loop
- **WHEN** the room for a turn is read
- **THEN** 1436, 3900, 1650 or 1169 MB are still due, a turn counts as 1536, 4000, 2001 or 1536 MB, and as many turns fit as the rest pays for

#### Scenario: idle loops owe the turns that can start at once {#testing/FR-12282/S2}
- **GIVEN** a slice with a reserve of 4096 MB and three loops of 100 MB; or those beside a loop of 2000 MB; or loops of 67, 100, 150 and 230 MB with an answer of 300 MB
- **WHEN** the room for a turn is read, and by `lagrange-lane-gate` the room for a run
- **THEN** 1436, 2872 or 2737 MB are still due, and with the reserve that is never under the growth of all of them together

#### Scenario: a loop that waits owes nothing {#testing/FR-12282/S3}
- **GIVEN** a slice with a loop of 130 MB with the client of a gate that polls beside its VM and an answer of 148 MB that also runs `flock`; or four such units of 67, 150, 230 and 300 MB and a loop of 100 MB that runs an agent; or one loop of 100 MB with a second `beam.smp`, with a process whose name does not read, with its VM alone, or with a client that does not poll
- **WHEN** the room for a turn is read, and by `lagrange-lane-gate` the room for a run
- **THEN** 0, 1436 or 1436 MB are still due, and a lane with the same processes owes what it did
