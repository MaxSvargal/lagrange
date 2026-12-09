## Why

Owner, 2026-12-09 (translated), after a manual run of tier routing on RESHER tasks: "This should be a deterministic check. Yes, fix it. Is there anything else like it?", "tasks.md drifting from the code must be fixed too", and "those three rules are only the first layer; find the other layers."

On 2026-12-09 eleven coder turns (sonnet at medium effort and opus, in pairs) took RESHER tasks that a script judged ready. None of them committed code:

- 156/2.1: a proposed SCR names the task (`Tasks: 2.1, 3.1, 4.1`). Both models stopped correctly, after 99.5k and 88.6k tokens.
- 139/1.2: a proposed SCR names it through a range that crosses groups (`Tasks: 1.2-13.2`). Both stopped, at 86.9k and 81.5k.
- 08/8.5: the code and test already exist on main and the task is unticked. Sonnet re-verified the task in 89.7k tokens and 190 s. Its commit was then refused because the claim remote did not answer, though the loop's watch had counted the same answer as a claim taken.
- 231/1.1: the design assumes every `%SystemActor{}` literal can gain a tenant. 23 literals on main do not have one, so opus stopped after 89k.
- 67/1.3, 112/6.2: unmet `depends_on`. Both models stopped.

The last two are not loop gaps. Run against the same tree, `Gatehouse.OpenSpec.Roadmap.build/1` holds 67/1.3, 112/6.2 and 139/1.2 (`verification/FR-9123`), so the loop would never pick them. The other cases are gaps. Each stop cost a full coder turn of about 90k tokens, because the blocker was found only after the coder had read the change.

`Gatehouse.OpenSpec.Scr` reads only `Covers: tasks.md#N` lines, and only to sanction an approval (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex:97`). `Tasks.pick/3` never asks whether an open SCR names a task (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:53-88`). `Lagrange.Loop.HealthPass.LandedDraft` finds landed work only for drafts (`coding-loop/FR-2044`), not for the open tasks of approved changes. The watch counts an unanswered claim as taken (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1498-1499`), while the task commit refuses on that same answer (`packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex:64-69`).

## What Changes

- **`verification/FR-9148`: an open SCR that names a task makes it unready.** `Gatehouse.OpenSpec.Ready` reports the error `:scr` for an open task named by an SCR of its change that is not accepted, applied, rejected, withdrawn or superseded. A task counts as named through a `Covers: tasks.md#N` line or through a `Tasks:` list (or a header the product lists in `scr: [task_headers:]`), including ranges such as `1.2-13.2` that cross groups.
- **`coding-loop/FR-2173`: pick skips what readiness refuses.** `Tasks.pick/3` skips tasks with an `:scr` error, as it already skips `:mix_task` and `:waits`, and records the SCR file as the reason.
- **`coding-loop/FR-2174`: landed work is verified, not rewritten.** An open task of an approved change counts as landed when every scenario id it names is cited by a tracked test on the base. The health pass reports such a task as `landed-open:REPO:CHANGE:TASK`. The loop sends it to a verify turn on the `mechanical` entry instead of a coder turn. The verify turn runs the task's `Verify:` command through the gate runner, injects the named fault and records the result. If the test is red, or the fault survives, the task goes back to its own tier.
- **`coding-loop/FR-2175`: a haiku triage turn checks the design's premise first.** Before the first coder turn of a `standard` or `deep` task in a change that is not `critical`, one triage turn runs on the scout entry. The task, the design decisions it cites and read-only search are its input, and it answers `ready` or `blocked: REASON` with file evidence. On `blocked`, the task is parked as `blocked_park` (`coding-loop/FR-779`) and an orchestrator notice is opened. The coder turn never starts.
- **`coding-loop/FR-2176`: an unanswered claim means the same thing everywhere.** If the claim remote does not answer, the task commit goes ahead the way the watch does. It records `claim_deferred`, and the lane's push takes the claim. A remote that answers with someone else's claim still refuses.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-9148` (added).
- `coding-loop`: `coding-loop/FR-2173`, `coding-loop/FR-2174`, `coding-loop/FR-2175`, `coding-loop/FR-2176` (added).

## Non-Goals

- A per-task `{after: CHANGE}` marker. `depends_on` with `verification/FR-9123` already holds the dependency cases measured here.
- Reading prose in `notes/dependencies.md`. Prose cannot be parsed reliably. Where a task waits on a change, the author adds that change to `depends_on`.
- Haiku triage for `critical` changes or guarded paths. Their coder runs on opus from the first call and reads the design anyway.
- Refusing an approval over an open SCR. Readiness only skips the task, and the rest of the change keeps moving.

## Metric

- `stopped_turns_per_week`: coder turns that end with no commit and a blocked report, from the event log.
  - Baseline: 11 of 11 in the 2026-12-09 manual run. Each cost 81-100k tokens. 8 of the 11 were caused by blockers that this change finds before the turn: 4 from an SCR, 2 from landed work, 2 from a stale premise.
  - Target: on the loop hosts, half as many as in the week before landing, within two weeks.
  - Guards: triage `blocked` answers that a person overturns stay at or below 10%, and triage tokens per task stay below 15% of a `standard` coder turn's median.
  - Details in design.md, Observability.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex` and `ready.ex`: the `:scr` finding.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex`: the deferred claim.
- `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`: pick kinds.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/landed_draft.ex`: the `landed-open` finding.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `prompt.ex`: the verify and triage turns.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`: `loop: [triage: false]`.
- Products: RESHER SCRs keep their Russian task headers, and RESHER adds that header to `scr: [task_headers:]` in its `.gatehouse.exs`.
