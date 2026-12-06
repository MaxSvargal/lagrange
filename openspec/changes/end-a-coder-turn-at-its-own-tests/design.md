## Context

A coder turn of the loop should spend its wall time editing. Today three things keep it waiting: the full gate in the slot after the turn (the default `task_gate: :sync`), a prompt and refusals that tell the coder to block on `mix gatehouse.heavy wait ID`, and a round cap that grows with the session budget. `check-each-task-commit-off-the-slot` already built the off-slot path (`Lagrange.Loop.TaskGate`, `coding-loop/FR-2026`) behind a switch; this change makes that path the default instead of adding another switch.

## Evidence

- MEASURED by the orchestrator on 178, 2026-12-06, RESHER loop (`mix lagrange.loop metrics`, `metrics --waste`): see proposal.md, Why (M2, M3, M4).
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:94` on baca39ef6: `task_gate: :sync` is the default; `./.gatehouse.exs:204` sets `:async` for the Lagrange loop only.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2904` on baca39ef6: `checked/7` runs `ticked_check/4`, the full gate, in the worktree when `async_gate?/1` is false.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:301` on baca39ef6: the cap is `session_tokens * soft_share / 8000`.
- `openspec/changes/make-coder-sessions-cheap-and-quiet/design.md`, D3: over the 40 newest coder sessions on dev1 the longest run of rounds without an edit was 31; a cap of 22 reached 4 of the 40, 2 of them sessions that never edited.

## Decisions

- **D1. The off-slot gate is the default; deleting `:sync` is its own step.** `task_gate:` defaults to `:async`, so a loop that names no mode (RESHER) moves off the slot with the release and no product config changes. Deleting `:sync` outright was tried in this lane: the package suite went from 12 failures on the base to 104, 92 of them tests that specify in-slot behaviour of other requirements (for example `coding-loop/FR-525/S4` harness park after a turn, `coding-loop/FR-1943/S1` harness rerun in the slot, `coding-loop/FR-051/S5` same-session repair, `coding-loop/FR-1511/S1` seat wait, `coding-loop/FR-644/S1` unkeyed scenarios at the last task). Each needs its requirement superseded or moved off the slot, which is task 3.1; until then the test case pins `:sync` where a test names no mode (`gate_default: true` opts out), and `:sync` runs only where a loop names it. The same run found the answer path building its state without `:guard`, a crash of every answered run under `:async`; the state now carries it. The plan run keeps its own gate: a plan writes no task commit to gate later.
- **D2. A refused poll says "end the turn".** The new `gate-poll` rule refuses `mix gatehouse.heavy` (any verb) and `mix gatehouse.passed` in a coder turn; the `until`, `while-true` and `sleep` refusals and both prompt lines that named `mix gatehouse.heavy wait ID` now say a gate is never waited on in a turn. `mix gatehouse.step` and `mix gatehouse.affected` stay allowed (`coding-loop/FR-480/S3`): they are the turn's own checks, not a wait. Lanes keep the heavy wait in the skill's Harness section.
- **D3. The red keeps its text.** `Prompt.red_commit/3` renders a red task commit for the next turn: its title says "fix these findings first", each finding keeps its lines (indented) up to 2000 characters. `Prompt.findings/2` keeps its one-line 300-character cut for every other list (`coding-loop/FR-279`). The block stays in the turn's first prompt after the role fields, so `coding-loop/FR-143` (a prompt opens with its role's fields) holds.
- **D4. N = 22, fixed.** 22 is the cap measured and approved at the 220k budget (Evidence, D3 of `make-coder-sessions-cheap-and-quiet`: under the longest idle run of 31, reaching 4 of 40 sessions). Rounds without an edit do not grow with the budget, so the 1M-budget loops get the same 22 instead of 100. Each turn now records `first_edit_round`; after a week the p90 of `first_edit_round` over the edited turns of `turn` events re-measures N.

## Expected numbers and how metrics show them

| Figure | Now (2026-12-05, RESHER) | Expected | Where it shows |
|---|---|---|---|
| Tool-wait share of turn wall | 62% to 89% per change | under 20% | `mix lagrange.loop metrics` `wait`, `metrics --by-change` |
| red_agent gate hours | 13.7 h, held in slots | under 6.9 h, none in a slot | `gate_spend` `red_agent` `wall_ms`; `task_verdict` events instead of in-slot `check` events |
| No-edit coder turns | 54% of 37 | under 20% | `gate_spend` `no_edit` over `turns` |
| Rounds a no-edit turn runs at a 1M budget | 110 (100 + 10 grace) | 32 (22 + 10) | `turn` `idle_capped` and `halted`, `first_edit_round` |

Why the gate hours halve: in the sync path each red_agent turn reran the full gate in the slot after every same-session repair (up to `repairs:` 2 more runs per red); off the slot a red costs the one gate run of its commit, and the fix rides in the next task commit's gate.

Before and after on fixtures (this change's tests):

- `coding-loop/FR-2069/S1`, two tasks, a gate that never answers: with the in-slot path the slot ran the full gate after each turn (two `precommit` runs in the slot); after, none, and both tasks close while the off-slot gates still run.
- `coding-loop/FR-2066/S1`: `mix gatehouse.heavy wait 41` ran (exit 0) before; it is refused with "end the turn" after.
- `coding-loop/FR-2067/S1`: a 400-character, five-line test failure reached the next prompt as one line cut at 300 characters; after, it arrives whole with its lines.
- `coding-loop/FR-1650/S2`, `coding-loop/FR-2068/S1`: the cap at a 100k budget was 10 and at 1M 100; it is 22 at both.

## Risks / Trade-offs

- [A product whose own tests or tools relied on the in-slot gate by default] -> it names `task_gate: :sync` until task 3.1 settles each requirement.
- [A coder never sees the full gate inside its turn] -> its focused tests and the guards run in the turn; the red arrives whole in the next prompt (D3).
- [22 rounds may cut a turn that reads a large change before its first edit] -> it ends with a partial note and continues in a fresh session (`coding-loop/FR-1650`); `first_edit_round` shows whether 22 is too low.

## Forward review

### Related changes

- `check-each-task-commit-off-the-slot`: extended; its off-slot path becomes the default and its red text keeps the failure's lines. Its fix-task and revert ladder (`coding-loop/FR-2027`) stays its own.
- `make-coder-sessions-cheap-and-quiet`: hotfixed; `coding-loop/FR-1650`'s default is a fixed 22.
- `stop-waiting-inside-a-coder-turn`: extended; the turn-waits rules gain `gate-poll` and lose the heavy wait in a coder turn.

### Options

Two-way door: a loop that names `task_gate: :sync` or `idle_rounds: N` gets the old behaviour back; the `gate-poll` rule goes with `turn_waits: :allow`.

### Load and time budget

The slot holds no full gate after a coder turn by default; the off-slot gate runs once per task commit, as `:async` already did on the Lagrange loop. The guards run in the slot: three `mix gatehouse.step` calls.

### Complexity

Unchanged: one gate run per task commit, one prompt block per red commit, at most `findings_shown` findings of 2000 characters each.

### Resource bounds

A red block holds at most 20 findings of 2000 characters, 40 KB, in one prompt.

### Recursion and re-entry

None: a red reaches the next turn of its change once and is dropped from the stash when delivered; three reds of one finding stall the change (`coding-loop/FR-2027`, existing).

### Failure and degraded mode

A guard step that cannot be read blocks nothing (`Lagrange.Loop.TaskGate.guards/2`); a harness red off the slot is rerun once, then dropped; the lander proves the change before it lands.

### Security and tenancy

No new account, key or path; `readonly` and `test_integrity` still run in front of each task commit.

### Public interface

`loop: [task_gate:]` default `:async`; `loop: [idle_rounds:]` default 22, `nil` refused; the `turn` event's `first_edit_round`; the `gate-poll` turn-waits rule; `Lagrange.Loop.Prompt.red_commit/3`.

### Observability

`task_gate_started` and `task_verdict` events per task commit; `metrics` `wait` and `gate_spend`'s `red_agent` and `no_edit`; the `turn` event's `first_edit_round` and `refused_waits`.

### Second and third step

Task 3.1: delete `task_gate: :sync` once each in-slot requirement is superseded or moved off the slot. Then re-measure N from the p90 of `first_edit_round`.
