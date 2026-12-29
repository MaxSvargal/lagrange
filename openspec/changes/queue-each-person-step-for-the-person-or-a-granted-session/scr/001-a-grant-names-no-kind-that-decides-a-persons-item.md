# SCR-001: a standing grant cannot let the orchestrator decide a person's item of the kind it names

Status: proposed

Recommended: accept; it adds one requirement next to FR-913 and changes no existing one

## Trigger

Signature: repeat-gap
Criterion: coding-loop/FR-913
Iterations affected: none, found before task 1.1
Cost to date on this criterion: $0.00

## Current text

> when a grant `to: orchestrator` lists `person_clear` for the item's repository, the item SHALL also name that grant.

## Why the loop cannot satisfy it

On 2026-12-29 the loop refused an answer of the orchestrator with "item
0f569957 is addressed to the person, so the orchestrator may not decide it",
although the person had given a standing grant in chat. The refusal is
`valid/3` in `packages/lagrange_loop/lib/lagrange/loop/decide.ex`, and
`ask_addressee/1` there sends every "change request filed:" ask to the person.

FR-913 and FR-914 cover person files only: the item names the grant, and a
person commit clears it. Neither lets `answer` or `decide --by orchestrator`
pass on a loop item. Two other texts come near and do not close the gap:

- `coding-loop/FR-10302` (`person_delegate: [to: :orchestrator, grant: N]`)
  delegates every person's item of a repository. It names no kind and keeps no
  product, money, stock, tenant or security item back.
- `coding-loop/FR-904` gives a grant `kinds` and `to: orchestrator`, but no
  kind in it reaches `decide.ex`.

So the person can delegate all of a repository's items or none.

## Fault layer

Spec. The code does what `coding-loop/FR-054` and FR-10302 say.

## Proposed replacement

> ### Requirement: `coding-loop/FR-NNN` - a grant that names an item's kind lets the orchestrator decide it
>
> `answer` and `decide --by orchestrator` SHALL be accepted on an item addressed to the person when a grant of the `grants:` table (`coding-loop/FR-904`) that is `to: orchestrator`, has not ended and covers the item's repository lists `person_decide:change_request` and the item is of kind `change_request`; the decision SHALL be recorded with `decided_by` `orchestrator (delegated, grant ID)`. Such an item SHALL stay the person's under every grant of this table unless its SCR file reads `Behavior change?` NO and a `Blast radius` of `contained` or `coupled`, and names no money, stock, tenant or security capability under `Capabilities affected`; an SCR that cannot be read SHALL count as the person's. An item of any other kind SHALL stay the person's.
>
> #### Scenario: a granted kind is decided and names its grant
> - **GIVEN** a grant `13` `to: orchestrator` listing `person_decide:change_request` for `lagrange`, and a person's item whose SCR reads Behavior change NO, Blast radius contained
> - **WHEN** the orchestrator answers it
> - **THEN** the item is decided by `orchestrator (delegated, grant 13)`
>
> #### Scenario: a product or critical item stays the person's
> - **GIVEN** the grant above and three items, whose SCRs read Behavior change YES, Blast radius critical, and no such line
> - **WHEN** the orchestrator answers each
> - **THEN** each is refused as addressed to the person and stays undecided

The refusal does not show the kind of item 0f569957; `change_request` is
inferred from `ask_addressee/1`, the one place a run's ask goes to the person.
The author who takes this up reserves the id and reads the grants through the
reader FR-904 builds, not a second one.

## Behavior change?

**YES**

The orchestrator may decide items it is refused today, once the person records
a grant with the new kind. Without such a grant nothing changes.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml
- [x] specs/coding-loop/spec.md
- [x] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-913

## Alternatives considered

- Set `person_delegate:` for the repository. It works today with no code, but
  it hands over product, money, stock, tenant and security items as well.
- Address contained change requests to the orchestrator in `ask_addressee/1`.
  It needs no grant, so the person could neither see nor end the permission.

## Decision

By:
Date:
Rationale:
