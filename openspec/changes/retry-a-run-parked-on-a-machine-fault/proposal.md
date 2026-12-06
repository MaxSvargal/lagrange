## Why

A run of the coding loop parks with an ask when its gate fails with no named step (a harness fault, parked at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2356`), when its base moved and conflicts with its branch, or when its coder finds no approved contract that the base already holds. None of the three is a question for anyone: on 2026-11-23 the orchestrator answered 22 such asks of the RESHER loop by hand with two fixed texts ("this was a harness fault, not your code ... merge main into the branch and redo this task" and "merge main (SHA) into the branch, resolve the conflicts ... and redo this task"). While such a run waits, the watch does not start its change again, so the changes that about 15 others wait on (RESHER 08, 151, 154, 12, 15) stand still.

The steward was meant to take routine decisions like these off the orchestrator (`coding-loop/FR-365`). It cannot today, and no policy entry can make it:

1. Its pass keeps only the stream rows of the repository it runs from, its own checkout `lagrange`, so no RESHER row is ever a trigger. The approved change `pass-every-repository-the-steward-policy-names` (`coding-loop/FR-620`) fixes that; none of its tasks is done.
2. A trigger matches row fields by exact text (`Policy.matches?/2`). An `ask` row has no field that names its kind: `ask` and `shape` hold the ask's text, and the text names the change, the branch, the gate log and the tree. A stale approval is a coder's own words. No exact text selects one kind across changes.
3. The only verb on an ask is `answer`, which hands text to the coder. A harness fault and a stale approval need the current base merged into the run's worktree before the task runs again, and a fixed policy text cannot name the base commit of the day. The `options` form of `answer` always fails on the host (`HostActions.choose/3`: "no model runner for the steward on this host").

## Evidence

- MEASURED 2026-11-23 about 09:10 MSK on dev1, `psql -d lagrange_loop_dev1`, table `task_runs`, `repo_root = /home/dev1/loops/resher`: 54 runs waiting and 60 stalled. Of the waiting runs, 13 are harness faults (changes 11, 15, 154, 176, 193, 196), 5 are base moves (08, 15, 193) and 2 are stale approvals (152, 217).
- MEASURED 2026-11-23 from the verdict stream `/var/lib/lagrange/verdicts/stream.jsonl`, `ask` rows of repository `resher` per UTC day, harness / base moved / stale approval / other: 2026-11-20 1/0/2/29; 2026-11-21 1/2/0/10; 2026-11-22 15/4/2/17; 2026-11-23 until 06:10 UTC 3/1/3/21. The peak is 21 machine asks on 2026-11-22, from 19 runs.
- MEASURED 2026-11-23 in the steward's decision log `/var/lib/lagrange/steward/decisions.tsv`: 1068 rows from 2026-11-19 to 2026-11-23, every one an `answer` of repository `lagrange` and every result `failed: no model runner for the steward on this host`; no row of `resher`. The state file `stream.jsonl.steward` holds 166 done keys (161 `answer-overflow-lagrange`, 5 `land-lagrange`) and no spend: the caps (`turns_per_day 40`, `tokens_per_day 4_000_000`) never bound. No steward hold is placed.
- Read on `origin/main` `c75688f9c`: `packages/lagrange_loop/lib/lagrange/loop/steward.ex:110` (`repo:` is the root's name), `:123` (`triggers/2` keeps that repository's rows); `steward/policy.ex:65` (exact match); `ask_stream.ex:41-56` (the `ask` row's fields); `steward/host_actions.ex:79-80` (`choose/3`); `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2356` (the harness ask), `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1000-1067` (the base-conflict park).
- Gate time on 2026-11-22: green 5.0 h, red_agent 92.0 h, harness 7.2 h; 75% of 64 coder turns made no edit.

## What Changes

- **A park names its machine kind (`coding-loop/FR-792`).** The runner, not a text match, sets `kind` on the run's ask and on its stream `ask` row: `harness` for a gate that named no step, `base_moved` for a base-conflict park, `stale_approval` for a park whose change has an approved contract on the base ref that the run's `HEAD` does not contain, `agent` otherwise. A policy trigger can then select a kind by exact text.
- **The steward retries a machine park (`coding-loop/FR-793`).** A new policy action `retry` on an `ask` row whose `kind` the entry lists: the steward fetches the base, merges it into the run's kept branch, and records a `retry` decision with `decided_by: steward`, which the watch delivers as it delivers an answer (`coding-loop/FR-462`): the task starts again on the merged branch with no coder text. A merge that conflicts is retried, for `base_moved` only, as the decision the orchestrator gave by hand: a coder turn that resolves the merge (`coding-loop/FR-382`) and runs the commit gate. A harness fault on a tree equal to the base's own tree, with no new base commit since, is not retried: it is the base's red, and it escalates once.
- **Retries are bounded (`coding-loop/FR-794`).** Per run by the entry's `limits: [per_run: N]` (default 2), per repository and UTC day by the new cap `retries_per_day`. A run past its bound, or a day past its cap, gets one orchestrator item, and the run keeps its ask.
- **The watch restarts a change held only by machine parks (`coding-loop/FR-795`).** A change whose every waiting run has kind `harness`, `base_moved` or `stale_approval` and has a retry left is not waiting on an answer: the watch starts its loop at the next tick after the steward recorded the retry, or after the base moved past the park when the steward is held or capped. The wait line of the change and of its dependants reads `retrying (KIND, try N of M)`.
- **A seat run whose output has no result line is not a harness fault (`coding-loop/FR-796`).** When the gate ran on a check seat (`lane-gate: seat N of REPO runs tree`) and its output carries no step line and no summary line, the check ends `environment: :seat_output`, and the runner runs the same check once on the local host before it judges the turn. `** (Mix) Can't continue due to errors on dependencies` is a slot fault, read as `coding-loop/FR-630` reads an unhealthy slot.

## Non-Goals

- Splitting overflows or resolving every base conflict by a standing setting: `decide-overflows-and-base-moves-by-a-standing-setting` (`coding-loop/FR-469`, `FR-470`) does that before a park, when a person sets `standing`. This change acts on parks already raised, under today's `:ask` default.
- Merging the base before a turn so that a stale approval is never asked: `draft/platform-1123b` (stale run bases, 2026-11-23) covers it. This change retries the runs already parked.
- The ref the base is merged by: the draft `bring-the-base-by-its-mirror-ref` (`coding-loop/FR-748`, `draft/answer-defects-1122`). The retry calls the same base-merge step and takes its resolver when it lands.
- Triage of failed loops (`coding-loop/FR-570`), stalled changes on a base move (`coding-loop/FR-476`), the steward item for host and harness parks (`coding-loop/FR-716`) and the rebuild of an all-foreign red (`coding-loop/FR-627` to `FR-630`): each keeps its own path; this change takes only waiting runs of the three kinds.
- A model runner for the steward's `options` answers.
- Each lane-gate seat's own test databases: the draft `give-each-lane-gate-seat-its-own-test-databases` (`draft/seat-test-databases-1122`).

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-792` to `FR-796`, the park's kind, the steward's `retry` action and its bounds, the watch's start of a change held only by machine parks, and the gate's reading of a seat run's output.
