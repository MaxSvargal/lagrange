## Context

See proposal.md, Why. The platform's member actions sit in the kernel's
`Lagrange.Accounts` and admit through two checks over `Binding.member?/2`.
A product's own resources already carry its own policies; only the
platform's actions are out of its reach.

## Goals / Non-Goals

Goal: a product with roles narrows the platform's member actions without
forking them. Non-goal: the platform knowing what a role is.

## Decisions

### D1. A port, not a role model

The authority is a behaviour with two callbacks:
`allow?(actor, organization, action, target)` and
`granted(membership, via, changeset)`. The product answers from its own
data. Alternatives: a role attribute on `Membership` (rejected: every
product would have to agree on roles, and `accounts/FR-054` keeps
membership a yes or no); a product policy module injected into each
resource (rejected: it reaches into resources the product does not own).

### D2. Wrap, do not replace, the member check

A new check runs `ActorIsOrganizationMember` (or its sibling) first and
asks the authority only for a member, so a non-member is refused by the
existing path (`accounts/FR-050`) and the authority never sees one.

### D3. The grant callback runs in the transaction

A broadcast after commit (`BroadcastMembershipChange`) is optional and
per user. A product role row written later leaves a window where a member
has no role; written in the transaction, there is none. The cost is that
a slow product callback slows the grant; the callback has a time budget.

### D4. Fail closed

This is the access path, the one place the user rule lets the platform
refuse. Anything but `true` refuses.

## Reuse record

- `Lagrange.Accounts.Checks.ActorIsOrganizationMember`,
  `ActorIsMemberOfMembershipsOrganization`: kept, wrapped.
- `Lagrange.Accounts.Binding.member?/2`: unchanged.
- `Lagrange.Product` declaration: one option added; the `identity`
  section is the candidate.
- `Lagrange.Tenancy.FairEngine`, extension queues (`platform/FR-072`):
  examined for per-tenant fairness; already enough, nothing added.
- `Lagrange.Accounts.Event`: unchanged; a refused action writes no event.
- Ash policies with `Ash.Policy.Check` modules: the mechanism used.

## Risks / Trade-offs

- [A product that refuses every withdrawal leaves people unable to leave]
  → leaving one's own membership is not asked of the authority; only
  withdrawing someone else is.
- [Withdrawing the last person who may manage locks an organization] →
  the product's `allow?` sees the target and can refuse it; the platform
  does not guess.
- [Domain joining lets a stranger in] → claiming and switching joining
  are member actions and go through the authority.

## Open Questions

- Should platform-drawn pages (members, invitations) name the tenant with
  the product's word through its Gettext backend, or keep `organization`?
- Is leaving one's own membership always allowed, or may a product refuse
  it (for example while the person holds an open cash shift)?
- Does the authority also gate billing actions a member can take
  (`lagrange_billing`), or only accounts in this change?
