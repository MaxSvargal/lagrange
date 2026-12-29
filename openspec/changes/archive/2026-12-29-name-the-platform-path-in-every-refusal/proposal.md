## Why

On 2026-12-07 an agent with the person's explicit word to approve drafts
spent three gate runs getting around `readonly`. The refusal ended "ask a
person" (`packages/gatehouse/lib/gatehouse/steps.ex:376` before
FR-9128), although `mix gatehouse.openspec.approve CHANGE --commit` was
the path. The same agent then hand-wrote `Approval-Rule: instruction`
trailers to let `test_integrity` take a person's word, since no task
writes them (`Gatehouse.Base.instruction/3` reads them;
`packages/gatehouse/lib/gatehouse/base.ex:496`). Five refusals still name
a person and no command: `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:319`
and `:335`, and `packages/gatehouse/lib/gatehouse/steps.ex:292`, `:316`
and `:456`.

The owner asked on 2026-12-07 to improve the system's prompts so an agent
sees what the platform gives.

## What Changes

- A refusal that defers to a person names the command that carries the
  person's act, and a test holds every step's fix and every row of
  `priv/refusal_fixes.tsv` to it.
- `mix gatehouse.instruct --covers GLOBS --words TEXT` writes the
  instruction commit `Gatehouse.Base.instruction/3` reads, in the
  person's name, and refuses for an `agent` or `runner` actor.
- `docs/agents/platform-paths.md` lists each act an agent may do in a
  person's name on their word, with its command, and the lane protocol
  and orchestrator skills point at it.

## Non-Goals

- Changing what any step checks or who may pass it.
- A catalogue of every mix task: `mix help` holds that.

## Capabilities

### Modified Capabilities

- `verification`: refusals name their person path; the instruct task;
  the platform paths document.

## Impact

`packages/gatehouse` (steps, test_integrity, refusal table, a new mix
task), `docs/agents/platform-paths.md`, two skills under
`packages/gatehouse_openspec/priv/claude_plugin/skills`.
