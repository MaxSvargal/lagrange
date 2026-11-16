## Why

RESHER's owner stated on 2026-11-05 how work is divided: a person works
with specifications only, and never writes or reviews code. Tools, gates,
the coding loop and its reviewing agent do the rest, archiving included.

The process text says otherwise in three places, and they disagree with
each other:

- Principle X says critical areas "remain human-authored" and that an
  agent "may implement them under review". `docs/agents/triage-labels.md`
  maps `critical` to `human-authored`, and `ready-for-human` to "Requires
  a human in the loop". Read literally, a person writes or reviews the
  code of every critical change. RESHER marks 61 of its 82 open changes
  `critical`.
- `openspec/config.yaml` says "Archive is the commit point of the spec,
  and is a human act", while the Development Workflow section of the
  principles gives archiving to "the runner or a human, never to the
  implementing agent".
- `autonomy:` is derived from `blast_radius:` (`openspec/config.yaml`,
  "not advisory"), yet every change stores both. RESHER's 82 changes hold
  the pair one to one (1 contained/agent, 20 coupled/agent+review, 61
  critical/human): a second copy of one fact, with its own vocabulary in
  each product.

And approving a change is a hand edit of its metadata. A person who
approves a wave of twenty changes edits twenty files, and nothing stops
an agent from writing the same line.

## What Changes

- **Principle X is amended** (text in `person/002-principle-x.patch`). A person's
  acts are approving a change's proposal and specs, answering an ask,
  deciding a Spec Change Request the reviewing agent may not decide,
  reviewing results, and amending the principles. The plan carries the
  person's approval under the written rule `plan_approval: auto` unless
  the reviewing agent finds something. Code is written by an
  implementing agent and judged by the gates and an independent
  reviewing agent; the runner archives. The reviewing agent decides
  other Spec Change Requests within limits the principle names. Blast
  radius decides how much judging a change gets before it lands, and a
  `critical` result needs a person's acceptance; it does not decide who
  writes the code.
- **`mix gatehouse.openspec.approve`** approves the changes a person or
  the orchestrator names in one run and one commit, records which of the
  two approved and under which rule, and refuses an agent or runner
  actor. `--by orchestrator` refuses what the person must decide: the
  principles, the OpenSpec settings, a `critical` change, a contract
  wider than its proposal. The approve command is the only way a
  contract reaches `contract.yaml`.
- **Three actors.** `GATEHOUSE_ACTOR` is `agent` for an agent session,
  `runner` for the loop's own commits, unset for a person
  (`verification/FR-1003`). The status
  check refuses an agent's diff that moves a change to `approved`.
- **A proposed contract has a checked place.** Lagrange sets
  `proposed_contract: "proposed/contract.yaml"`, a planner writes the
  contract there, and `mix gatehouse.openspec.check` checks it against
  the change's specs and tasks (`verification/FR-1033`). The contract
  drafts kept outside the repository retire.
- **`autonomy:` goes.** `blast_radius:` is the only stored fact; the
  status check reports an `autonomy:` key, and `--fix` removes it.
- `openspec/config.yaml`, `docs/agents/triage-labels.md` and
  `docs/agents/conventions.md` follow: archive belongs to the runner after
  its finish checks, and "ready for an agent" is `status: approved`.

## Non-Goals

- Changing what an agent may write: specifications, contracts and the
  principles stay read-only to an implementing agent, and a Spec Change
  Request stays the way to dispute one.
- The reviewing agent and the loop's finish: `coding-loop/FR-019` in
  `review-and-land-a-finished-change`.
- A web page for approving. The command and the loop's MCP tool cover it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1008` to `verification/FR-1010`
  and `verification/FR-1033`.

## Impact

- `packages/gatehouse_openspec`: `mix gatehouse.openspec.approve`; the
  status check's agent rule and the `autonomy:` finding; the proposed
  contract check. Not in the
  package yet: `GATEHOUSE_ACTOR` (`grade-what-an-agent-changed`) and the
  metadata writer (`read-a-products-openspec-dialect`).
- `packages/gatehouse_openspec/priv/openspec/principles.md`: Principle X,
  applied by a person (Governance); `templates/scr.md`'s "Behavior
  change?" line follows it.
- `openspec/config.yaml`, `docs/agents/triage-labels.md`,
  `docs/agents/conventions.md`; `.gatehouse.exs` gains
  `proposed_contract:`.

## Consumers

- RESHER: its `autonomy` goes from 82 changes through `--fix`, once it
  renames its `x-*` keys (`read-a-products-openspec-dialect`); its `openspec/config.yaml` text on autonomy is the owner's to
  change. Cost: one owner edit. Escape hatch: none short of dropping the
  status check from the gate; the finding blocks like the others.
- axonn, Reelsberry: the same `--fix`. Cost: none beyond it.
