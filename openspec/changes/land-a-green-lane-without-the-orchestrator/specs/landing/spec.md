## ADDED Requirements

### Requirement: `coding-loop/FR-682` - the lander proves a lane on a remote seat and waits out a busy seat

When `.gatehouse.exs` sets `land: [proof: :remote]`, the lander's
`prepush` step of `coding-loop/FR-155` SHALL send the lane's clean head to
the repository's remote seats (`Gatehouse.HeavyRun.Remote.seats/1`), the
seats the host seats file names (`testing/FR-1437`) first and the others
after them, each in their order, as a `prepush` run of `lagrange-lane-gate` (`deployment/FR-422`),
and SHALL NOT take a local heavy seat. A seat that refuses the run SHALL
pass it to the next seat. When every seat refused, or a started run ended
with exit 75, 129 or 255, the lander SHALL try the seats again after
`proof_retry_s` seconds (default 60), up to `proof_attempts` rounds
(default 5). When the rounds are spent, the entry SHALL stay queued, the
land log SHALL hold one `waiting` outcome naming each seat and its last
reason, the run SHALL end there, and `mix gatehouse.land run` SHALL exit
75. A started run with any other non-zero exit SHALL fail the step
`prepush` naming the seat and the exit, with no retry. With
`land: [proof: :local]` (the default) the step runs as before.

#### Scenario: a busy seat passes the proof on {#coding-loop/FR-682/S1}
- **GIVEN** `land: [proof: :remote]`, remote seats `a` that refuses with exit 75 and `b` that runs the gate green, and a queued lane `x`
- **WHEN** the lander runs
- **THEN** `b` ran `prepush` on `x`'s head, `x` is landed on the base, and `a` ran nothing

#### Scenario: every seat busy leaves the entry waiting {#coding-loop/FR-682/S2}
- **GIVEN** the same setting with `proof_attempts: 2`, both seats refusing, and a queued lane `x`
- **WHEN** `mix gatehouse.land run` runs
- **THEN** each seat was asked twice, `x` is still queued, the land log's last outcome is `waiting` for `x` naming `a` and `b`, the base is unchanged and the command exits 75

#### Scenario: a red proof is the lane's {#coding-loop/FR-682/S3}
- **GIVEN** the same setting and seat `a` whose run exits 1
- **WHEN** the lander runs
- **THEN** `x` fails at step `prepush` with a finding naming `a` and exit 1, and `a` was asked once

#### Scenario: a lost connection is tried again {#coding-loop/FR-682/S4}
- **GIVEN** the same setting and seat `a` whose first run exits 255 and second run exits 0
- **WHEN** the lander runs
- **THEN** `a` was asked twice and `x` is landed

#### Scenario: the host file's seats are asked first {#coding-loop/FR-682/S5}
- **GIVEN** `land: [proof: :remote]`, a checkout with the hand-back seat `dev1`, a host seats file naming `check` for it, both seats green, and a queued lane `x`
- **WHEN** the lander runs
- **THEN** `check` ran `prepush` on `x`'s head, `x` is landed, and `dev1` ran nothing

### Requirement: `coding-loop/FR-683` - each landing carries its lead time

A `landed` outcome in the land log SHALL carry `queued`, the time the
branch's entry was first queued (kept when a new head replaced it), and
`lead_s`, the whole seconds from `queued` to the landing. `mix
gatehouse.land status` SHALL print `lead: median M min, p90 P min over N
landings` over the last 20 landed outcomes that carry `lead_s`, or `lead:
none yet` when there are none.

#### Scenario: the lead time survives a new head {#coding-loop/FR-683/S1}
- **GIVEN** lane `x` queued at 10:00 and queued again with a new head at 10:20
- **WHEN** the lander lands it at 10:50
- **THEN** the landed outcome has `queued` 10:00 and `lead_s` 3000

#### Scenario: status prints the lead {#coding-loop/FR-683/S2}
- **GIVEN** a land log with landed outcomes of `lead_s` 600, 1200 and 3600 and one failed outcome
- **WHEN** `mix gatehouse.land status` runs
- **THEN** it prints `lead: median 20 min, p90 60 min over 3 landings`

### Requirement: `coding-loop/FR-684` - the watch runs the after-landing commands once per base head

For a repository whose `loop:` section sets `after_landing:`, a list of
commands each given as a list of arguments, the watch SHALL, at a tick
whose base head differs from the head it last ran them at, run each
command in order in the repository's checkout, record one
`after_landing` event per command with the command, the head, its exit
and its seconds, and then record the head. A command that fails SHALL
open one inbox item keyed `after-landing:` and the command, naming the
head and its last lines, and SHALL NOT stop the other commands or the
tick. A tick at the recorded head SHALL run none.

#### Scenario: once per head {#coding-loop/FR-684/S1}
- **GIVEN** `after_landing: [["c1"], ["c2"]]` and a base at commit A
- **WHEN** the watch ticks twice at A, the base moves to B, and it ticks again
- **THEN** `c1` then `c2` ran once at A and once at B, and four `after_landing` events name their heads

#### Scenario: a failing command stops nothing {#coding-loop/FR-684/S2}
- **GIVEN** `after_landing: [["c1"], ["c2"]]` where `c1` exits 1
- **WHEN** the watch ticks at A, and again at B where `c1` still fails
- **THEN** `c2` ran at A and at B, and one inbox item `after-landing: c1` names B

### Requirement: `coding-loop/FR-685` - a landing pushes only to the mirror on its host

A loop landing with `push: true` SHALL push only when `origin`'s push URL
names a path on this machine, an absolute path or a `file://` URL. With
any other URL it SHALL push nothing, leave the base where it was, and
fail the landing at step `push` naming the URL.

#### Scenario: the host mirror takes the push {#coding-loop/FR-685/S1}
- **GIVEN** a loop with `push: true` whose `origin` is a bare repository at a local path
- **WHEN** a lane lands
- **THEN** `origin`'s `main` names the merge

#### Scenario: any other origin is refused {#coding-loop/FR-685/S2}
- **GIVEN** the same loop whose `origin` push URL is `ssh://git@example.invalid/x.git`
- **WHEN** a lane lands
- **THEN** the landing fails at step `push` naming that URL, nothing was pushed, and the local base is unchanged
