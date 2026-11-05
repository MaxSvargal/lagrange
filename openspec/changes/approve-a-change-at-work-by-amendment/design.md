## Context

`Gatehouse.OpenSpec.Approve` refuses any change whose status is not
`draft` or `approved`. That fits a draft that has not been started, and
fails a lane that implemented a draft while its contract waited: the
lane's `tasks.md` is ticked, the status reads `in-progress`, and the
contract is still `proposed/contract.yaml`. The same refusal blocks an
amendment, a lane that finds the approved contract wrong and proposes a
replacement (`version-the-public-surface`).

## Goals / Non-Goals

**Goals:** approve a proposed contract over a change at work, say in the
commit which kind it was, keep every existing refusal, and stop a ticked
task from sitting over an unapproved contract.

**Non-Goals:** weakening any check, or letting a lane approve for itself.

## Decisions

### D1. The status stays, the contract moves

The approval writes the status only for a `draft`. An `in-progress`
change keeps it, so the change's history stays true: the work began
before the contract was approved, and the commit says so. The proposed
file replaces `contract.yaml` whole, because `proposed/contract.yaml` is
the contract the change will be graded against, not a patch to it. The
approver reads the diff in the commit.

### D2. Two kinds, named in a trailer

`amendment` is an `in-progress` change that already has a
`contract.yaml`. `retroactive` is one that has none and has a ticked task:
the work came first. An `in-progress` change with no ticked task and no
contract has done nothing to approve after the fact, so it is refused
with that reason. The trailer reads `Approval-Kind: amendment`, or
`retroactive`, or both words when one run approves both. A draft carries
no such trailer, so its commit is as it was.

### D3. Nothing else relaxes

The refusal order is unchanged for a draft. For a change at work the
status-check verdict, `openspec validate --strict`, the proposed-contract
findings and, with `--by orchestrator`, the escalation reasons all apply.
`verified` and `archived` changes stay refused as "is verified; only a
draft is approved". The `--check` dry run reports the kind it would
approve and writes nothing.

### D4. The check is on the tree, not the diff

A ticked task over a missing `contract.yaml` is a fact of the tree, so
`Gatehouse.OpenSpec.TickedWithoutContract` reads the tree like its
neighbours, and a lane that ticks early fails `mix openspec.check`. Only
`skip_specs: true` changes are exempt, because they state no behavior and
carry no contract. There is no baseline: the changes the check names today
are cleared by approving them.

## Risks / Trade-offs

- The check fails on every change in that state at once, including this
  one until it is approved. That is the point; the fix is one approve run.
- `verification/spec.md` is near its bytes row; two requirements add about
  3,000 bytes. The archive raises the row with a reason, or the
  `bring-the-other-specs-under-their-bytes-ceilings` draft moves
  requirements out first.
