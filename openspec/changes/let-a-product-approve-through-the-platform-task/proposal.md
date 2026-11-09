## Why

RESHER keeps its own approval task (`tools/gates/approve.ex`, 367
lines) beside the platform's because `Gatehouse.OpenSpec.Approve` lacks
three things a product's process relies on. Each gap lets a change
reach `approved` in a state the person did not see, or tells a script
that nothing went wrong when nothing happened.

- **The contract's tests stay behind.** With
  `openspec: [proposed_contract: "proposed/contract.yaml"]` the platform
  moves only that file. A planner also writes the contract's tests to
  `proposed/contract/`; after approval they sit outside `contract/`,
  where the readonly globs and the graders (`changes/*/contract/*.exs`)
  never see them, and the approved contract names tests that do not
  exist at their paths.
- **`autonomy:` is not an escalation.** `Gatehouse.OpenSpec.Escalation`
  leaves `blast_radius: critical`, principles, settings and a widened
  contract to the person. A change whose `autonomy:` says a person
  writes or approves it (`human-authored` in Lagrange's vocabulary,
  `human` in RESHER's) is approved by `--by orchestrator` like any
  other.
- **A re-run on an approved change is an empty success.** `refusal/6`
  accepts `status: approved`, `write/3` writes nothing, and the task
  prints `approved <name>` and exits 0 (`approve_test.exs`, "an approved
  change with no proposed contract has nothing to commit"). A script or
  a loop that approves twice cannot tell a no-op from an approval.

A fourth gap has no answer in either task: after approval `contract/`
is read-only to agents, so a contract test an agent writes later (for a
scenario the approved contract already names, whose test did not exist
yet) has no lawful place. Lanes put it beside the change or leave the
scenario ungraded.

## What Changes

- Approval moves the proposed contract's tests folder with the proposed
  contract: `proposed/contract/` becomes `contract/` in the same write.
  It refuses, writing nothing, when a test the proposed contract names
  under `contract/` is missing from the folder, when the folder is
  empty, or when a target already exists while its source waits. Other
  entries of `proposed/` are named and left in place.
- `--by orchestrator` refuses a change whose `autonomy:` names a person
  (`human-authored` or `human`), as it refuses a critical one.
- A change that is not a draft and has nothing waiting in `proposed/`
  is refused with a reason and a `fix:` line, and the task exits
  non-zero. An approved change with something waiting needs
  `--reapprove`, as an in-progress one does under `verification/FR-1103`.
- After approval an agent writes a new contract test to
  `proposed/contract/`. `--reapprove` on an approved or in-progress
  change moves those files into `contract/` when the approved contract
  names each, never over an existing test, and keeps the status. The
  lane protocol skill tells the agent where to write and tells the
  person the one command to run.

## Non-Goals

- Changing RESHER. Its move to the platform task is its own change
  (RESHER 151, task 2.1); this change makes that move a thin alias.
- One change per run. The platform approves several names in one run,
  each refused or approved on its own; a product may pass one.
- Moving files in `proposed/` other than the contract and its tests.
  Their place stays the person's decision.
- Letting an agent actor approve or re-approve anything.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1114`, `verification/FR-1115`,
  `verification/FR-1116` and `verification/FR-1117`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Approve` (tests folder,
  status refusal, re-approval of an approved change),
  `Gatehouse.OpenSpec.ProposedContract` (tests named but missing),
  `Gatehouse.OpenSpec.Escalation` (`autonomy:`), the approval mix task's
  exit status and its doc, `CHANGELOG.md` (a breaking entry: a re-run on
  an approved change now exits non-zero).
- `priv/claude_plugin/skills/lagrange-lane-protocol`: where a contract
  test written after approval goes.

## Consumers

- RESHER: replaces `tools/gates/approve.ex` with an alias of the
  platform task under `openspec: [proposed_contract:
  "proposed/contract.yaml"]`; its own tests of the task move to the
  platform's.
  Cost: one alias line and the deletion.
- Axonn, Reelsberry: a script that re-runs approval on an approved
  change sees exit 1 instead of 0; the CHANGELOG entry names the
  migration.
  Cost: none in code.
  Escape hatch: check the status first, or pass `--reapprove`.
