## MODIFIED Requirements

### Requirement: `coding-loop/FR-015` — the watch starts an approved change once its dependencies are archived

`mix lagrange.loop watch` SHALL, at a configured interval, fetch the
product's base and start one loop for each change whose metadata on the
base reads approved, read through the product's dialect
(`verification/FR-999`), that is planned as `verification/FR-1011` reads
it, whose every `depends_on` is archived on the base, and that has no
live or finished loop. Blast radius SHALL NOT decide
whether the watch starts a change. Each start SHALL be a run event naming
the commit it was read from.

A code loop that ended `refused`, decided before any coder turn, SHALL
count as finished only while the base commit the watch reads is the one
that loop was started from; once the base moves, the watch SHALL start its
change again. A finished code loop that ended `orphaned`, its owner process
found gone by the watch, SHALL NOT count as finished while the change has fewer than
three code loops besides refused ones and every one of them ended
`orphaned`. The watch SHALL
start such a change again under the same limits, locks and holds, cutting
the change's branch from the branch of its newest orphaned loop that
still exists, so the commits and the closed tasks there are kept, or from
the base when none exists, and its start event SHALL name that branch. A
change whose code loops were orphaned three times, and only orphaned,
SHALL NOT start again; while it is approved on the base the watch SHALL
keep one inbox item addressed to the person for it, naming the count and
the command that runs it from its newest loop.

#### Scenario: dependencies archived {#coding-loop/FR-015/S1}
- **GIVEN** the base holds approved change C depending on B, and B is archived
- **WHEN** the watch reads the base twice
- **THEN** one loop runs C, and its first event names the base's commit

#### Scenario: a dependency still open {#coding-loop/FR-015/S2}
- **GIVEN** approved change C depending on B, and B is approved but not archived
- **WHEN** the watch reads the base
- **THEN** it starts B and not C, and `status` lists C as waiting on B

#### Scenario: a critical change {#coding-loop/FR-015/S3}
- **WHEN** the base holds a change with `status: approved` and `blast_radius: critical` and no open dependency
- **THEN** the watch starts its loop

#### Scenario: an orphaned loop resumes from its branch {#coding-loop/FR-015/S4}
- **GIVEN** approved change C with tasks 1.1 and 1.2, and a code loop of C whose owner process is gone and whose branch holds the commit of 1.1 with 1.1 ticked
- **WHEN** the watch reads the base, and the loop it starts runs
- **THEN** it marks the old loop `orphaned` and failed, starts C with the old branch as its start point and names it in the start event, and the new branch holds the old commits and runs only 1.2; with no old branch it starts C from the base

#### Scenario: a loop that failed on its own {#coding-loop/FR-015/S5}
- **GIVEN** approved change C with a code loop that ended failed with a `crashed` event, and later an orphaned loop of C
- **WHEN** the watch reads the base, before and after the orphaned loop
- **THEN** it starts no loop of C either time

#### Scenario: orphaned three times {#coding-loop/FR-015/S6}
- **GIVEN** approved change C whose three code loops were each orphaned
- **WHEN** the watch reads the base twice
- **THEN** it starts no loop of C, and the inbox holds one item addressed to the person naming three orphans and `mix lagrange.loop run C --from` the newest loop; with two orphaned loops it starts C

#### Scenario: a refused loop {#coding-loop/FR-015/S7}
- **GIVEN** approved change C whose only code loop, started from base commit X, ended `refused`
- **WHEN** the watch reads the base at X, and then at a later commit Y
- **THEN** it starts no loop of C at X, and starts C again from the base at Y
