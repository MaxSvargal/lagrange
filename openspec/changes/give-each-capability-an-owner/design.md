## Context

`Gatehouse.OpenSpec.Approve` sets a change's status to `approved` in one
run for any person, records who in commit trailers, and has two
delegated forms: `--by orchestrator` and `--by-rule`. The person queue
(`Gatehouse.OpenSpec.PersonQueue`, `verification/FR-1065` to `FR-1068`)
derives a person's items from the repository, for one person. The loop
addresses an item to the person or to the orchestrator
(`coding-loop/FR-054`), never to a named person. The ids check
(`Gatehouse.OpenSpec.Ids`) compares ADDED ids across open changes and
branches. None of these knows that a product has more than one person.

## Goals / Non-Goals

Goals: a change cannot become `approved` without an owner of each owned
capability it touches; two drafts that edit one requirement are found
before either is approved; a person's inbox and queue show what is
theirs. Non-Goals are in the proposal.

## Decided

- **Owners live in the product repository.** Decided 2026-11-06 by the
  orchestrator: capability owners are `.gatehouse.exs`
  `openspec: [owners:]` in the product's repository, not rows on the
  host (D1). Reason: ownership travels with the specs.
- **`approve` refuses an unordered overlap with an approved change.**
  Decided 2026-11-06 by the orchestrator: approving a change that
  overlaps an already approved or `in-progress` change without a
  `depends_on` order is refused, rather than approved with its archive
  held (D4). Reason: it fails early, at approval, not at archive.

## Decisions

### D1. The capability is the unit of ownership

A delta's directory under `specs/` names its capability, so the touched
set is exact with no inference. Resource owners (the deferred
`verification/FR-1019` in `infer-dependencies-from-contracts`) would need
the contract graph and a resource-to-person map; a capability map is one
line per capability and covers the case the owner described: the person
who knows the domain decides on it. A product that later wants
resource owners can refine within a capability.

### D2. Partial approvals are recorded, the status flips once

`approved_by:` is a list in the change's metadata, written through the
dialect (`verification/FR-1024`), each entry `NAME:by`. The status is a
function of that list and the owners setting, computed by
`Gatehouse.OpenSpec.Owners.waiting/2`, so a later change of owners is
picked up on the next approve run without rewriting history. The status
stays `draft` while some capability waits, so the loop's start rule
(`approved` only) needs no change and a half-approved change never
starts.

### D3. Delegated approvals act within their person's capabilities

`--by orchestrator` and `--by-rule` already name the person they act for
(`person:` in `approve/3`). Counting their approval for every capability
would let one person's orchestrator approve another's domain, which is
the hole this change closes. Counting it for none would stop the
standing rule on any product that sets owners. Within the person's own
capabilities plus the unowned ones is the same authority the person
has.

### D4. Overlap is found across branches, refused only against committed work

Two drafts on two people's branches are the common case on a team, so
the scan reads every unmerged local and remote-tracking branch with
`git ls-tree` and `git show`, the way the ids check reads branches.
Draft against draft is advisory: either may be dropped. Against an
`approved` or `in-progress` change, approving the second makes the lost
text likely, because both will archive; so `approve` refuses with the
fix. Archive order is not a fix by itself: the later archive replaces
the requirement with its own text, whichever it is.

### D5. Owners filter, they do not gate, the inbox

An item filtered to its owners could stall the loop when the owner is
away. So `persons:` filters what each person sees, items with no owners
reach everyone, and an answer from anyone is taken and recorded. Only
approval is gated by ownership; a question is not.

## Alternatives rejected

- **Owners on the host** (`lagrange_persons` rows carry capabilities).
  Rejected (Decided above): who owns billing is a fact about the
  product, it should be reviewed with the product, and a product runs
  on more than one host (staging and production).
- **Approve, then hold the later archive until ordered.** Rejected
  (Decided above): the person who approved learns of the conflict only
  when the archive stops, after the work is done.
- **CODEOWNERS file.** It maps paths, not capabilities, has no notion of
  delegated approval, and Lagrange approves locally, not on a forge.
- **Blocking precommit on any overlap.** A person drafting B while A is
  a draft would be stopped for someone else's work; advisory is enough
  until one side is committed to.

## Enforcement

- `Approve` computes the status from `Owners.waiting/2`; there is no
  other writer of `status: approved` in the package
  (`verification/FR-1136/S1` to `S4`).
- `mix openspec.check` runs `Overlaps` in `mix precommit`, so every
  commit on a branch with an overlap prints it (`verification/FR-1137/S1`).
- `approve` calls `Overlaps` for each named change before writing
  (`verification/FR-1137/S4`).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.OpenSpec.Approve` and its `by:`/`person:` options | Extended; the delegated forms already name their person. |
| `Gatehouse.OpenSpec.Metadata` and the dialect | Reused to write `approved_by:`. |
| `Gatehouse.OpenSpec.Ids` branch reading | Reused for the overlap scan's branch list and file reads. |
| `Gatehouse.OpenSpec.Status` reach over `depends_on` | Reused for "ordered". |
| `Gatehouse.OpenSpec.PersonQueue` | Extended with a person filter and one item kind. |
| `coding-loop/FR-054` addressee and `inbox` | Extended with `persons:`. |

## Risks / Trade-offs

- A stale remote-tracking branch can hide an overlap or report one that
  was fixed; the finding names the branch so a person can fetch.
- The ten overlaps on this tree will print on every precommit until
  ordered; that noise is the point, but it lands on everyone at once.
- An owner who leaves the team blocks approval of their capabilities
  until the setting changes; the waiting output names them.

## Migration Plan

No product sets `owners:` today, so approval is unchanged. The overlap
finding is new on every product at once; it is advisory.

## Open Questions

None. Both questions are decided above.
