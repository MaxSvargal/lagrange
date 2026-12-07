## Why

On 2026-12-07 the owner told an agent to run the site-manifest changes,
which approves their drafts, and then: "you may commit approved contracts
in my name when I have explicitly allowed it; fix the rule." The agent
ran `mix gatehouse.openspec.approve` and its own `git commit` of the
result was refused by the `readonly` step
(`packages/gatehouse/lib/gatehouse/readonly.ex:51`): an approved
change's `contract.yaml` added against `main`. The refusal's fix line
(`packages/gatehouse/lib/gatehouse/steps.ex:327`) said "ask a person to
make it" and did not name the path the platform already has:
`mix gatehouse.openspec.approve CHANGE --commit` writes one commit with
`Approved-By: person`, `Approval-Rule: by-name` and `Person:`.

That commit, once made, still fails every later agent commit on the same
branch until the branch lands, because the step reads the whole range
from the base and passes only a draft's contract (`verification/FR-1342`)
and a person's ceiling raise (`verification/FR-1277`).

## What Changes

- **An approval commit opens its contract** (`verification/FR-9128`):
  the `readonly` step passes a change's `contract.yaml` when every commit
  between the fork point and `HEAD` that changes it carries
  `Approved-By: person` or `orchestrator`, a non-empty `Approval-Rule:`,
  and a `Person:` whose email is the commit's author (and is listed in
  `persons:` when that setting is present), changes nothing outside the
  changes root, and the working tree leaves the file as committed.
- **The refusal names the path**: the step's fix line says an approved
  contract changes only by `mix gatehouse.openspec.approve CHANGE
  --commit`, which an agent runs only on the person's explicit word in
  the conversation.
- **The rule text follows**: the lane protocol and orchestrator skills
  and `docs/agents/conventions.md` say an agent may approve in a person's
  name only on that person's explicit permission, through the task's
  `--commit`, never by editing a contract or status by hand.

## Non-Goals

- An agent approving on its own judgement: `--by orchestrator` keeps its
  escalation list, and an `agent` or `runner` actor stays refused by the
  task.
- Hand-written trailers: a commit that carries them is judged by the same
  rule; the author check is the same trust the ceiling raise has.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-9128`.

## Impact

- `gatehouse`: `Gatehouse.Readonly` and the `:readonly` step's fix line.
- `gatehouse_openspec`: the lane protocol and orchestrator skills.
- `docs/agents/conventions.md`.
