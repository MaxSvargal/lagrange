# SCR-006: tasks 1.1, 1.2, 2.1, 3.1 and 3.3 describe a design that later changes replaced

Status: accepted
Covers: openspec/changes/queue-answers-for-the-supervised-loop/tasks.md#1.1, #1.2, #2.1, #3.1, #3.3

Recommended: accept; keep the behaviour the person sees, state it in the terms of the delivery that main runs, and withdraw `coding-loop/FR-303` and the turn limits of `coding-loop/FR-296`.

<!-- Written by the agent that detected the problem (lane lgqueue-1224). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-295`, `coding-loop/FR-296` (limits, S1, S2, S4), `coding-loop/FR-303`
Iterations affected: 0 (read against main before building)
Cost to date on this criterion: not measured

## Current text

> `coding-loop/FR-295`: `mix lagrange.loop answer RUN TEXT` SHALL only store the answer on the waiting run, move the run to `answered` [...] A second answer to an `answered` run SHALL replace the queued one. [...] SHALL NOT deliver it again before 10 seconds times 2 to the power of the number of faults minus 1 have passed

> `coding-loop/FR-296`: Every agent turn the loop starts SHALL end when the agent has written no output for `loop: [turn_silence:]` (default 300 seconds), or when it has run for `loop: [turn_lifetime:]` (default 3600 seconds) [...] SHALL put each run of it that was delivering an answer back to `answered`, once per answer

> `coding-loop/FR-303`: `mix lagrange.loop run` and `mix lagrange.loop plan` SHALL record a request [...] and SHALL start no loop themselves.

## Why the loop cannot satisfy it

- Tasks 1.1 and 1.2. The answer already returns at once and the watch already delivers it: the decision is held on the ask's open inbox item, and the run stays `waiting` (`coding-loop/FR-461`, `answer_record_test.exs`; `coding-loop/FR-462/S1` to `S4`, `watch_deliver_test.exs`). A state `answered` would be a second store of the same fact. A second, different answer is refused, naming who decided first (`coding-loop/FR-461/S3`), so it cannot also replace the first. The retry is at once, then 60 seconds doubling, and stops after two failures on one cause (`coding-loop/FR-10180`, `delivery_outcome_test.exs`), so it cannot also wait 10 seconds doubling.
- Task 2.1. A run started by hand takes a slot of the same pool, or waits for one, in its own unit (`coding-loop/FR-552`, `coding-loop/FR-553`, `hand_run_slot_test.exs`). A request queue that forbids the command to start a loop contradicts that.
- Task 3.1. A silent turn is ended after `loop: [silent_minutes:]`, 30 by default (`agent/silent_turn_test.exs`, `agent/cut_turn_test.exs`), and a turn ends after 6 hours (`agent/cli.ex`). One Bash call of a lane may be quiet for 10 minutes, so a limit of 300 seconds ends healthy turns, and one hour cuts a long turn that works.
- Task 3.3. The redelivery is built in `Lagrange.Loop.Reap`: the first time the process of an answer dies, the decision stays recorded and the delivery pass delivers it once more; the second time the ask waits on a new answer (`watch_reap_test.exs`, "an answer whose process died is delivered once more, then asked again"). S1 as written needs the state `answered` and the `kill_unit` fault of the simulation, so its scenario has no test yet.

## Fault layer

Spec

The behaviour exists on main under later requirements; the text of this change names states, limits and a queue that contradict them.

## Proposed replacement

`coding-loop/FR-295` and `coding-loop/FR-303`: withdrawn, as `coding-loop/FR-461`, `coding-loop/FR-462`, `coding-loop/FR-10180`, `coding-loop/FR-552` and `coding-loop/FR-553` hold the behaviour. `coding-loop/FR-005` names `coding-loop/FR-462` in place of `coding-loop/FR-295`.

`coding-loop/FR-296`:

> When the reap pass of `coding-loop/FR-381` returns a run to `waiting`
> because the process that ran its answer is gone, it SHALL keep the
> decision of a person or of the orchestrator recorded, once per answer, so
> that the watch delivers it again with no new answer; when the process of
> that second delivery is gone too, the ask SHALL wait on a new answer. When
> a runner resumes a session, for an answer or a reaped run's retry, the
> session's peak and the run's spent tokens SHALL start from the values its
> last `turn` event recorded, never from 0.

`coding-loop/FR-296/S1`:

> - **GIVEN** a waiting run R with a recorded answer whose answer process died during the coder's turn
> - **WHEN** the watch ticks
> - **THEN** R is `waiting` with its ask and ref, its decision is still recorded and the same tick starts its delivery; when that process dies too, the next tick starts no delivery and R waits on a new answer

`coding-loop/FR-296/S2` and `S4`: withdrawn. `S3`: unchanged.

tasks.md: 1.1, 1.2, 2.1 and 3.1 removed; 3.3 verified by `watch_reap_test.exs`.

## Behavior change?

**YES**

Against the approved text: a second answer stays refused instead of replacing the first, a silent turn ends after 30 minutes instead of 5, and `run` keeps starting its own loop. Against main nothing changes, except the redelivery that this lane built.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: none in this change
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-295`, `coding-loop/FR-296`, `coding-loop/FR-303`, `coding-loop/FR-005`)
- [ ] design.md (D1 to D4), proposal.md
- [ ] tasks.md (1.1, 1.2, 2.1, 3.1, 3.3)
- [ ] tests for `coding-loop/FR-296/S1`: tag the test of `watch_reap_test.exs`

## Alternatives considered

- Build the state, the queue and the limits as written. Rejected: a second mechanism beside the delivery units, against accepted requirements, and quiet healthy turns would be cut.
- Let a second answer replace a queued one that no delivery took yet. It would serve a person who corrects themselves. Not proposed here because it changes `coding-loop/FR-461/S3`; `mix lagrange.loop undecide` of `end-and-repair-parked-runs` (`coding-loop/FR-507`) covers that need.

## Decision

By: orchestrator, under the owner's standing grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: The text describes a design that later accepted requirements replaced; main already behaves this way and its tests hold it. Only the one redelivery is new.
