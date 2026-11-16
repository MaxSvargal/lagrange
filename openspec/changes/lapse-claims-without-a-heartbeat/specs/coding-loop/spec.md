## ADDED Requirements

### Requirement: `coding-loop/FR-344` - a claim is refreshed while its holder lives, lapses without it on any host, and the watch reports it once

A holder SHALL refresh its claim on `refs/claims/<change>` while it is
alive: the watch on every tick for each claim it holds, a lane when it
runs `mix lagrange.loop claim CHANGE` for a change it already holds and
when it records a task with `mix gatehouse.openspec.task_commit`. A refresh
SHALL replace the ref under the same lease as a replacement
(`coding-loop/FR-241`) and SHALL keep the holder. A claim not refreshed
for `claim_lapse` (default 6 hours) SHALL count as none for every reader
on every host, in addition to the rule of `coding-loop/FR-241` for a
holder that is on the reader's host and gone. A claim whose holder name
begins with `freeze/` SHALL never lapse, by either rule. When the watch
reads a claim that lapsed, it SHALL open one inbox item addressed to the
orchestrator naming the change, the holder, its host and the time of the
last refresh, and SHALL NOT open a second item for the same claim.

#### Scenario: a claim of another host that was not refreshed lapses {#coding-loop/FR-344/S1}
- **GIVEN** an approved change C, prioritized, claimed seven hours ago by `lane/old` on host `laptop` whose worktree the watch's host cannot see, with no refresh since
- **WHEN** the watch ticks
- **THEN** it starts C's loop, and exactly one orchestrator inbox item names C, `lane/old`, `laptop` and the time of the last refresh; a second tick opens no second item

#### Scenario: a refreshed claim holds {#coding-loop/FR-344/S2}
- **GIVEN** a claim on C by `lane/live` on another host made seven hours ago and refreshed 20 minutes ago by `mix lagrange.loop claim C`
- **WHEN** the watch ticks
- **THEN** it starts no loop of C and `status` names `lane/live` as the holder, and no inbox item is opened

#### Scenario: a freeze never lapses {#coding-loop/FR-344/S3}
- **GIVEN** a claim on C by `freeze/foundations` made 30 days ago, never refreshed, on this host with no such checkout, and another on D on another host
- **WHEN** the watch ticks and a lane runs `mix lagrange.loop claim C`
- **THEN** C and D stay claimed by the freeze, the lane's claim is refused naming the freeze, and no inbox item is opened

#### Scenario: the watch and a task commit refresh {#coding-loop/FR-344/S4}
- **GIVEN** the watch's claim on C made two hours ago, and a claim by `lane/x` on D made two hours ago
- **WHEN** the watch ticks, and `mix gatehouse.openspec.task_commit D 1.1` runs in the checkout of `lane/x`
- **THEN** both refs name a time within the last minute, and their holders are unchanged

### Requirement: `coding-loop/FR-345` - `release` drops several claims or all of one holder's

`mix lagrange.loop release [--force] CHANGE...` SHALL drop the claim on
each named change as `release CHANGE` does for one (`coding-loop/FR-241`),
go on past a change whose release fails, print one line per change and
exit non-zero when any failed. `mix lagrange.loop release --holder NAME`
SHALL drop every claim whose holder is exactly NAME, whoever runs it,
naming each change and the holder it dropped, and SHALL drop none when no
claim names NAME. A claim held by a name that begins with `freeze/` SHALL
be dropped only by `--holder` with that exact name, never by `--force`
with a change list alone.

#### Scenario: several changes in one call {#coding-loop/FR-345/S1}
- **GIVEN** claims on A and B by `lane/old` and on C by `lane/live`
- **WHEN** `mix lagrange.loop release --force A B C D` runs
- **THEN** A, B and C are dropped each with its holder named, D prints that it is not claimed, and the exit is zero

#### Scenario: all claims of one holder {#coding-loop/FR-345/S2}
- **GIVEN** 40 claims by `lane/old` and 2 by `lane/live`
- **WHEN** `mix lagrange.loop release --holder lane/old` runs, and then `release --holder lane/none`
- **THEN** the first drops exactly the 40 and names each, the 2 remain, and the second drops nothing and says no claim names `lane/none`

#### Scenario: a freeze needs its exact name {#coding-loop/FR-345/S3}
- **GIVEN** a claim on A by `freeze/foundations`
- **WHEN** `mix lagrange.loop release --force A` runs, and then `release --holder freeze/foundations`
- **THEN** the first refuses naming the freeze and drops nothing and exits non-zero; the second drops it

#### Scenario: one remote failure does not stop the rest {#coding-loop/FR-345/S4}
- **GIVEN** claims on A and B, and a remote that rejects the deletion of A only
- **WHEN** `mix lagrange.loop release --force A B` runs
- **THEN** B is dropped, A is reported as not dropped, and the exit is non-zero
