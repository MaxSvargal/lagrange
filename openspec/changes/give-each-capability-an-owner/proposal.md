## Why

The owner is moving to several people driving loops on one server, each
from their own chat. Today any person may approve any change
(`verification/FR-1008`), the orchestrator approves on a person's behalf
(`--by orchestrator`) and a standing rule approves a class of drafts
(`verification/FR-1108`). With one person that was right. With a team it
means the person who knows the billing rules is not asked before a change
to billing is approved, and the loop's questions about a change
(`coding-loop/FR-054`) reach whoever reads the inbox first.

`infer-dependencies-from-contracts` deferred resource owners (its
design, Deferred: "Build it when a product has more than one person
approving changes"). That time has come.

A second gap opens with several people writing drafts at once. Two open
changes may each MODIFY the same requirement. The ids check
(`Gatehouse.OpenSpec.Ids`) catches two ADDED ids that collide, not two
MODIFIED deltas of one id, and archiving the second change replaces the
requirement with its text and silently drops the first change's edit.
On this tree, on 2026-11-06, ten requirement ids are modified by two or
three open changes; `harden-the-shared-host` and `host-owns-the-machine`
are both `in-progress`, both modify `deployment/FR-203` and
`deployment/FR-209`, and neither depends on the other.

## What Changes

- **Owners per capability, and approval by owners**
  (`verification/FR-1136`). A product names owners per capability in
  `.gatehouse.exs` `openspec: [owners:]`. Approving a change records
  each approver; the change becomes `approved` once every owned
  capability its deltas touch has an approval from one of its owners. A
  capability with no owners keeps today's rule. An orchestrator or
  standing-rule approval counts only for the capabilities the person it
  acts for owns.
- **Overlapping edits are found and ordered before they are approved**
  (`verification/FR-1137`). `Gatehouse.OpenSpec.Overlaps` reads the open
  changes on the checkout and on unmerged local and remote-tracking
  branches, and names every pair that modifies, removes or renames the
  same requirement without a `depends_on` order between them.
  `mix openspec.check` prints them as advisory findings, the owners of
  the capability get an item, and `approve` refuses a change that
  overlaps an approved or `in-progress` change it is not ordered with.
- **The loop's questions go to the owners** (`coding-loop/FR-175`). A
  person item (`coding-loop/FR-054`) about a change carries
  `capability_owners`, the owners of the capabilities it touches, and
  `on_wait` notifies the change owner of `coding-loop/FR-183` and then
  each capability owner, each person once. An owner's email with no
  rights row on the host is named by `status` and the host drift check,
  and the item still reaches the others. `inbox --for person NAME` and
  `mix gatehouse.openspec.person --person NAME` show a person only what
  is theirs, plus what no one owns.

## Non-Goals

- Who a person is on the host and what each may run there:
  `know-who-drives-the-loop` on `lane/team-loop`. This change reads a
  person's name; it does not authenticate one.
- Owners per resource, per file or per requirement. A capability is the
  unit people already split work by, and its directory is what a delta
  names.
- Quorum or more than one owner's approval per capability. Any one owner
  of each touched capability is enough.
- Merging two overlapping deltas. The fix is a `depends_on` and a rebase
  of the later delta's text onto the earlier one, which a person does.
- Changing the standing-rule classes (`verification/FR-1108`) or the
  orchestrator's escalation list.

## Assumptions

- An owner is named by email, which is the same on every host. On a
  host the loop joins it to the rights row whose `email` matches
  (`deployment/FR-244`, `know-who-drives-the-loop`) to find the account;
  elsewhere the approving person's email is the checkout's
  `git config user.email` (decided 2026-11-06 by the orchestrator,
  design).
- Owners live in the product's repository, not on the host, so a change
  to who owns what is itself reviewed and versioned and travels with the
  specs (decided 2026-11-06 by the orchestrator, design).
- Remote-tracking branches are as fresh as the last fetch; the overlap
  scan does not fetch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1136` and `verification/FR-1137`.
- `coding-loop`: adds `coding-loop/FR-175`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Approve` records
  approvers in metadata (`approved_by:`) and decides the status from the
  owners; a new `Gatehouse.OpenSpec.Owners` (settings, touched
  capabilities) and `Gatehouse.OpenSpec.Overlaps`; `PersonQueue` gains an
  owner filter and an overlap item; `openspec: [owners:]` setting.
- `packages/lagrange_loop`: person items carry `capability_owners`;
  the `on_wait` input gains `capability_owners` and the merged
  `addressees`; the email join to the rights file; `status` names
  unmatched owners; `inbox` and the MCP inbox tool filter by person.

## Consumers

- RESHER: names owners for its accounting and stock capabilities first.
  Cost: one settings entry per capability. Escape hatch: no `owners:`
  keeps today's approval.
- Lagrange itself: the overlap finding names the ten pairs on this tree
  at once; each needs a `depends_on` or a rebase before it archives.
- axonn, Reelsberry. Cost: none until they set owners.
