## ADDED Requirements

### Requirement: `verification/FR-1136` - a change is approved by an owner of each capability it touches

A product MAY name owners per capability in `.gatehouse.exs`
`openspec: [owners: %{"CAPABILITY" => ["EMAIL", ...]}]`, naming each
owner by email. An approval is an owner's when the approving person's
email equals the owner's, ignoring case: on a host the email of the
person's rights row (`deployment/FR-244`), which the loop passes as the
approval's author (`coding-loop/FR-181`), and elsewhere the checkout's
`git config user.email`. A
change's touched capabilities SHALL be the directories under its
`specs/`. `mix gatehouse.openspec.approve` SHALL record each approval it
makes in the change's metadata as `approved_by:`, one entry per
approver with the run's `by` (person, orchestrator or rule), and SHALL
set the status to `approved` only when every touched capability that
has owners holds an approval from one of its owners; until then the
change SHALL keep its status, and the command SHALL print which
capabilities still wait and their owners. An approval by a person SHALL
count for every capability that person owns and every capability with
no owners. An approval `--by orchestrator` or `--by-rule` SHALL count
only for the capabilities the person it acts for owns, and for
capabilities with no owners. A change that touches no owned capability
SHALL be approved as `verification/FR-1008` says. An owners entry that
names a capability with no directory under `openspec/specs` SHALL be a
finding of `mix openspec.check`. The approval commit's trailers SHALL
name each approver of the run.

#### Scenario: one owner of each touched capability {#verification/FR-1136/S1}
- **GIVEN** `owners: %{"billing" => ["ana@x"], "stock" => ["ivan@x"]}` and a valid draft whose deltas touch `billing` and `stock`
- **WHEN** ana@x approves it, and later ivan@x approves it
- **THEN** after the first run the change is still a draft with `approved_by:` naming ana@x and the output names `stock` waiting on ivan@x, and after the second it is `approved`

#### Scenario: a person who owns nothing it touches {#verification/FR-1136/S2}
- **GIVEN** the owners of S1 and a draft touching only `billing`
- **WHEN** ivan@x approves it
- **THEN** the approval is recorded, the change stays a draft, and the output names `billing` waiting on ana@x

#### Scenario: an unowned capability keeps today's rule {#verification/FR-1136/S3}
- **GIVEN** the owners of S1 and a draft touching only `studio`
- **WHEN** any person approves it
- **THEN** it is `approved` in that run

#### Scenario: the orchestrator acts only within its person's capabilities {#verification/FR-1136/S4}
- **GIVEN** the owners of S1 and a draft touching `billing` and `stock`
- **WHEN** the orchestrator approves it `--by orchestrator` for ana@x
- **THEN** the approval counts for `billing` only, and the change waits on ivan@x for `stock`

#### Scenario: a stale owner entry {#verification/FR-1136/S5}
- **GIVEN** `owners: %{"biling" => ["ana@x"]}` and no `openspec/specs/biling`
- **WHEN** `mix openspec.check` runs
- **THEN** it names `biling` as an owner entry for no capability

### Requirement: `verification/FR-1137` - two open changes that edit one requirement are ordered before they are approved

`Gatehouse.OpenSpec.Overlaps` SHALL read the open changes (those not
under `archive/`) on the checkout and, without a checkout or a fetch,
on every local and remote-tracking branch not merged into the base, and
SHALL name every pair of distinct changes whose deltas both MODIFY,
REMOVE or RENAME the same requirement id, or one of which does so to an
id the other ADDS, where neither change reaches the other through
`depends_on`. A change on two branches SHALL be one change, read from
the branch with the latest commit. `mix openspec.check` SHALL print
each pair as an advisory finding naming the id, both changes, their
branches and statuses, and the fix: a `depends_on` from the later to
the earlier and its delta rebased onto the earlier one's text. Each
pair SHALL be an item in the person queue (`verification/FR-1065`) for
the owners of the requirement's capability (`verification/FR-1136`).
`mix gatehouse.openspec.approve` SHALL refuse a change in such a pair
whose other change is `approved` or `in-progress`, naming the pair and
the fix, and SHALL approve the rest of the run.

#### Scenario: two unordered edits of one requirement {#verification/FR-1137/S1}
- **GIVEN** open changes A and B on the checkout, both modifying `deployment/FR-203`, with no `depends_on` between them
- **WHEN** `mix openspec.check` runs
- **THEN** it prints one advisory finding naming `deployment/FR-203`, A, B and the fix, and exits 0

#### Scenario: an order clears the finding {#verification/FR-1137/S2}
- **GIVEN** the changes of S1 with B `depends_on: [A]`
- **WHEN** `mix openspec.check` runs
- **THEN** it prints no overlap finding

#### Scenario: an overlap on another branch {#verification/FR-1137/S3}
- **GIVEN** A on the checkout and B only on an unmerged local branch, both removing `testing/FR-901`
- **WHEN** `mix openspec.check` runs
- **THEN** the finding names B with its branch, and nothing was checked out or fetched

#### Scenario: approve refuses against an approved overlap {#verification/FR-1137/S4}
- **GIVEN** A approved and B a valid draft, both modifying `verification/FR-071`, unordered, and C a valid draft with no overlap
- **WHEN** a person approves B and C in one run
- **THEN** B is refused naming A, `verification/FR-071` and the fix, B stays a draft, and C is approved

#### Scenario: the owners hear of it {#verification/FR-1137/S5}
- **GIVEN** the pair of S1 and `owners: %{"deployment" => ["ana@x"]}`
- **WHEN** ana@x runs `mix gatehouse.openspec.person --person ana@x`
- **THEN** the pair is an item with the fix as its command
