## Why

The coder's system prompt gives one rule for a blocker
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:18`): "When the task
cannot be done in this checkout, because another change has not landed, a
step needs a person, or a machine is missing, set `blocked` to that
blocker and change nothing." `blocked` is a free string in the closing
note's schema (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:52`),
and the runner parks any non-empty string as an ask
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2537`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2630`). The prompt
names what is a blocker but not what is not, so on 2026-11-23 coders of
both loops set `blocked` for:

- "task 2.1 depends on task 1.1, which has not landed on this branch";
- "Gate not run: queued behind mix gatehouse.run prepush";
- "I didn't see a test result or run mix precommit";
- "a person has to commit the test edit (test_integrity)".

None of them needs a person. The first is a wait the runner can clear;
the second is a queue the coder should wait on or leave to the runner's
gate, as `<long_jobs>` already says
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:35`); the third is
the runner's own proof (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:21`);
the fourth is a test edit the approved
`accept-the-test-edits-a-change-declares` (`verification/FR-1389`)
accepts when the change declares it. Each became an ask the orchestrator
answers by hand.

## What Changes

- **`coding-loop/FR-777`: the prompt names what is not a blocker.** The
  blocker sentence is replaced by text that names the four kinds, says
  which the runner waits on and which it asks about, asks for evidence,
  and lists a queued gate, an unseen test result and a declared test edit
  as never blockers. The three tagged blocks of `coding-loop/FR-483` stay
  as they are.
- **`coding-loop/FR-778`: `blocked` is a structured field.** The closing
  note's `blocked` is an object with `kind` (`waits_on_task`,
  `waits_on_change`, `needs_person`, `missing_machine`), `on` (the task or
  change waited on) and `evidence`. A string from an older session is
  still accepted.
- **`coding-loop/FR-779`: the runner routes a blocked note by its kind.**
  `waits_on_task` and `waits_on_change` become holds that lift by
  themselves; only `needs_person` and `missing_machine` become asks, and
  the ask carries the kind and the evidence. Each blocked note is counted
  by kind in the daily figures.
- **`coding-loop/FR-780`: a blocked note that is not one goes back once.**
  A note with no evidence, a `needs_person` whose evidence is a
  `test_integrity` finding on a test file the change declares, or one
  whose evidence is a queued gate, is not parked: the runner resumes the
  session once with the rule it broke.

## Non-Goals

- The holds themselves (`after:TASK`, `gate:SEAT`), their lift checks and
  the withdrawal of a dependency ask read from text: draft
  `automate-the-orchestrators-routine-found-on-1123`
  (`coding-loop/FR-766`, branch `draft/automate-routine-1123`). This
  change gives the runner the kind from the coder, so the hold no longer
  depends on matching text, and adds the `change:NAME` hold.
- Reading task numbers from an ask: approved
  `keep-a-product-loop-moving-in-task-order` (`coding-loop/FR-528`).
- Which test edits pass and how a change declares them: approved
  `accept-the-test-edits-a-change-declares` (`verification/FR-1389`,
  `verification/FR-1390`).
- The three tagged blocks and their examples: approved
  `stop-waiting-inside-a-coder-turn` (`coding-loop/FR-483`), unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-777` to `coding-loop/FR-780` (added).

## Assumptions

- The agent CLI enforces the `--json-schema` it is given, so an object
  `blocked` arrives as an object.
- `coding-loop/FR-766` lands before or with FR-779; until it does, a
  `waits_on_task` note parks as today with its kind in the ask.

## Consumers

- Lagrange: its loop on `dev1` (`/home/dev1/loops/lagrange`); every
  coder session reads the system prompt.
  Cost: a longer first paragraph (about 900 bytes, estimated from design D1's text), a schema change, a
  routing step in the runner.
  Escape hatch: a string `blocked` still parks as today.
- RESHER: `mix.exs` depends on `lagrange_loop`; its loop on `dev1`
  (`/home/dev1/loops/resher`) produced two of the four asks of the Why.
  Cost: none until it moves its pin; then the same prompt and schema.
  Escape hatch: the same.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Asks from a blocked note that names a task, a change, a queued gate, an unseen test result or a declared test edit | 4 kinds seen on 2026-11-23 | 0 |
| Blocked notes with no evidence that reach the inbox | not counted | 0 |
| Blocked notes counted by kind per day | not counted | one figure per kind |
