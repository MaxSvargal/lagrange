## Context

`Gatehouse.OpenSpec.Approve` (225 lines, MEASURED 2026-11-06) approves
named changes after strict validation, the status check, the proposed
contract's findings and, for `--by orchestrator`,
`Gatehouse.OpenSpec.Escalation`. It moves the file the
`proposed_contract:` setting names to `contract.yaml` and nothing else.
`refusal/6` passes `status: draft` and `status: approved`; `write/3`
skips the status write for an approved change, so a re-run with no
proposed contract returns `{:ok, %{approved: [name], commit: nil}}` and
the task prints `approved <name>` and exits 0.

RESHER's `tools/gates/approve.ex` (367 lines, MEASURED 2026-11-06) was
written to the platform task's rules so it could later become an alias,
and differs in exactly the points this change takes over: it moves
`proposed/contract/` with `proposed/contract.yaml`, checks that every
test the proposed contract names under `contract/` is in the folder,
refuses a taken target, names other `proposed/` entries without moving
them, escalates `autonomy: human` for the orchestrator, and refuses an
approved change. It also tracks moved files with `git mv`, and treats a
target that exists with no source as already moved by hand.

`remove-the-places-agents-get-stuck` (approved) adds `--reapprove` for
an in-progress change (`verification/FR-1103`, its task 3.3, open).
`renumber-approved-ids-through-a-proposed-contract` (draft) adds
`--ids-only`, whose refusal points at a full re-approval.

## Decisions

### D1. The tests folder is derived from the contract file

No new setting. The tests folder is the proposed contract's path with
its extension dropped: `proposed/contract.yaml` gives
`proposed/contract/`, and its target is `contract/`. A product that
names another path gets the folder beside it by the same rule. Moving
the folder is a rename of the whole folder when `contract/` is absent;
the refusal when it is present (`verification/FR-1114/S3`) keeps an
approved test from being overwritten. A target present with no source
waiting is not a conflict: it was moved earlier, and only the status
is written. The move uses `git mv` for tracked files and a rename for
untracked ones, so the approval commit shows renames.

### D2. Missing tests are a proposed-contract finding

`Gatehouse.OpenSpec.ProposedContract.change_findings/3` gains the
check that each `test: contract/...` row has its file in the tests
folder, and that the folder is not empty when present. The status
check and `mix openspec.check` then report the gap on the draft,
before anyone runs approval, and approval refuses by the same finding.

### D3. Autonomy joins the escalation list

`Escalation.reasons/3` adds `autonomy: <value>` when the value is
`human-authored` or `human`. Both are listed because Lagrange's
vocabulary (`docs/agents/triage-labels.md`) says `human-authored` and a
product's dialect may say `human`; neither needs a setting. A person
approving by name is not refused, as for `critical`.

### D4. Only a draft approves without a flag

`refusal/6` passes `approved` only under `--reapprove`, joining
`in-progress` there. Without it the reason is "already approved" plus a
`fix:` line from `verification/FR-1102`'s table: `--reapprove` when the
proposed folder holds anything, "nothing waits in proposed/" when it
does not. The task already exits non-zero when any change is refused,
so no exit logic changes. Under `--reapprove` with nothing waiting the
change is refused the same way, so the task never prints `approved`
for a run that wrote nothing.

### D5. A late contract test goes through re-approval

After approval the agent writes the test to `proposed/contract/`,
outside `contract/`, which a product's `readonly:` globs protect. `--reapprove`
moves each file in it to `contract/` file by file (the folder rename of
D1 applies only when `contract/` is absent). The files must be named
by `contract.yaml`, or by the proposed contract when one also waits; an
unnamed file or a taken target refuses the change and moves nothing.
The status stays. The commit's trailers carry `Approval-Rule:` as for
any re-approval. This adds no flag: a new test for a named scenario is
the smallest re-approval there is, and the orchestrator may run it
unless `Escalation` names the change. The lane protocol skill's
hand-back reference says where the agent writes the file and that the
hand-back names `--reapprove` for the orchestrator.

## Reuse record

- `Gatehouse.OpenSpec.Approve`, `ProposedContract`, `Escalation` and
  the task's exit rule do the work; the change adds checks to each.
- `verification/FR-1103`'s `--reapprove` is the only path for an
  approved or in-progress change; `verification/FR-1102`'s `fix:`
  lines carry the hint.
- RESHER's `tools/gates/approve.ex` is the reference behaviour; its
  tests are ported as fixtures in Lagrange's names, and no product name
  enters the package.

## Enforcement

The scenarios of `verification/FR-1114` to `FR-1117` in
`packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs`,
run by `package_tests`. The existing test "an approved change with no
proposed contract has nothing to commit" is replaced by
`verification/FR-1116/S1`.

## Risks

- A product script that re-runs approval and expects exit 0 breaks.
  The CHANGELOG's Breaking entry names the change and the migration.
- A lane that finishes before `remove-the-places-agents-get-stuck` 3.3
  lands has no `--reapprove`. Tasks 3.1 and 4.1 wait on it; tasks 1.x
  and 2.1 do not.

## Open Questions

None.
