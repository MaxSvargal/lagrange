## Why

A coder whose task is written and whose only missing step is a check that this checkout cannot run (another host, a person, a deploy, real model calls, money, a multi-day measurement, another repository) records `needs_person` or `missing_machine`, and the runner parks the run on an ask to the person (`coding-loop/FR-779`). The operator answers these asks with one standing answer, and the orchestrator copies it by hand into every ask. The steward cannot do it: its rules are `base_conflict`, `waits_on_task`, `harness_fixed`, `overflow` and `waits_on_change` (`packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:21`), and it decides as the orchestrator, which may not decide an item addressed to the person (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:327`).

Nothing in the coder's note tells a check that needs another place from code that is not written yet: the note has `kind`, `on`, `evidence` and `text` (`coding-loop/FR-778`).

## Evidence

- On 2026-12-07 the orchestrator answered 86 asks by hand with one standing operator answer. Its text, in the operator's words:
  > do everything this checkout can do now. A step needing another host, a person, a deploy, real model calls, money, multi-day measurement or another repo goes as one line under '## Deferred checks' at the end of tasks.md; tick the task with 'Verify: deferred, see Deferred checks'; never deploy, pay or touch production.
- Asks the standing answer must not reach, from the same day: Axonn kit-core-layer tasks blocked because the functions belong in the Lagrange kit; that needs a Lagrange change, not a deferred check.

## What Changes

- **The coder's blocked note names its step (`coding-loop/FR-2153`).** The note's `blocked` object takes an optional `step`, `build` or `check`: `check` when the task's code is done in this checkout and only its check or verification needs another place. The coder's prompt says when to set it. The runner carries it into the ask as `; step: check` inside the evidence parentheses and into the `verdict` event as `blocked_step`. A note without `step` parks as today.
- **The steward answers a check-only ask with the operator's standing answer (`coding-loop/FR-2154`).** A rule `deferred_check` answers an ask of kind `needs_person` or `missing_machine` with `step: check` and no `on`, with the text of its policy entry's `answer`, in the name of the entry's `given_by` person and with the surface `standing:ENTRY`. It does not answer when the step is `build` or absent, when the note names another change or repository in `on`, or when the change or the ask's text or evidence meets the steward's fixed deny list (`coding-loop/FR-368`: production, money, tenants, security). It goes live through its own shadow pass (`coding-loop/FR-1655`).

## Non-Goals

- Running the deferred checks; they wait under `## Deferred checks` for whoever can run them.
- Answering an ask whose code must live in another repository; that needs a change there.
- Widening the deny list or letting a policy entry narrow it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2153` and `coding-loop/FR-2154`.

## Metric

- Check-only asks answered by hand: 86 on 2026-12-07. Target under 5 a day, read from decided asks whose ask carries `step: check` and whose surface is not `standing:`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Blocked` (the `step` field and the ask text), `Lagrange.Loop.Prompt` (the closing note schema and one prompt sentence), `Lagrange.Loop.Steward.AskRules` (the `deferred_check` rule), `Lagrange.Loop.Steward.Policy` (the `given_by` limit), `Lagrange.Loop.Decide` (a standing decision on a person item), `priv/steward.example.exs`.
- No resource or migration.
