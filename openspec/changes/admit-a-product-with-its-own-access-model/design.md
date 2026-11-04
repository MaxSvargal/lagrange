## Context

See proposal.md, Why. The platform's member actions sit in the kernel's
`Lagrange.Accounts` and admit through three checks over `Binding.member?/2`
(`ActorIsOrganizationMember`, `ActorIsMemberOfMembershipsOrganization`,
`ActorIsMemberOfClaimsOrganization`).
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

A new check runs `ActorIsOrganizationMember` (or one of its siblings) first and
asks the authority only for a member, so a non-member is refused by the
existing path (`accounts/FR-050`) and the authority never sees one.

### D3. The grant callback runs in the transaction

A broadcast after commit (`BroadcastMembershipChange`) is optional and
per user. A product role row written later leaves a window where a member
has no role; written in the transaction, there is none. The cost is that
a slow product callback slows the grant. Neither callback has a time
budget: enforcing one needs a second process on another database
connection, which would take `granted/3` out of the grant's transaction.

### D4. Fail closed

This is the access path, the one place the user rule lets the platform
refuse. Anything but `true` refuses.

### D9. The declaration types the option, no verifier

The `authority` option is typed `{:behaviour, Lagrange.Accounts.Authority}`,
Spark's own option type. Spark checks only that the value is a module; a
module missing `allow?/4` raises at the call, which refuses (D4), and a
missing `granted/3` raises inside the grant, which rolls it back.

### D10. Choices made while building

- The authority is read with `Lagrange.Config.product_fact/2` on each
  call, not from the cached declaration, so the configured product
  answers and a test can switch it.
- `target` is the row for a row action (the `Membership` for `:withdraw`,
  the `EmailDomainClaim` for `:set_joining` and `:release`) and the
  resource module for a create or a read. The module tells `:for_tenant`
  on `Event` apart from `:for_tenant` on `EmailDomainClaim`.
- A read the authority refuses falls through to the resource's existing
  filters (a person still reads their own rows), and a refused member sees
  nothing of the organization's side.
- `:grant` upserts, so `granted/3` may be called again for a membership
  that already exists; the product writes its role as an upsert.
- How a grant came is passed in the action context as `granted_via`
  (`:creation`, `:invitation`, `:domain`); a grant without it, such as an
  operator's, is `:platform`.
- A failing `granted/3` during organization creation rolls the grant back
  and leaves the organization `:provisioning`, which the existing
  creation flow already repairs or reports.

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

### D5. Platform pages keep the word `organization`

The members and invitations pages the platform draws keep `organization`.
A product that needs its own word draws its own pages over the same
actions, which FR-056 already narrows. Translating the platform's pages
through a product Gettext backend is a second mechanism for one consumer;
it waits for a second.

### D6. Leaving one's own membership is never asked

A withdrawal whose target is the actor's own membership is admitted by
the existing check alone (`accounts/FR-056/S3`). A product that must keep
a person in (an open cash shift, say) refuses the product action that
depends on that person instead; the platform never traps someone in an
organization. This answers the first risk above.

### D7. Billing is outside this change

The authority gates `lagrange_kernel` accounts actions only. Billing
actions a member can take belong to `lagrange_billing` and are not
consulted here; see Non-Goals in proposal.md.

### D8. A product's read filter stays in the product

A product's access port may want "which records may this member read".
For the platform's own reads (members, invitations, events) FR-056 answers
yes or no per organization, which is all those reads need. Row filters
over the product's own records stay in the product's own policies, where
Ash already applies them.

## Enforcement

The authority check is an `Ash.Policy.Check` placed in the resources'
`policies` blocks, so Ash runs it on every action call, whatever surface
calls it. A test (`accounts/FR-056/S1`) proves the refusal through
`Ash.create/2` with an actor, not through a page. The grant callback runs
from an `Ash.Resource.Change` on each grant action, inside its
transaction (`accounts/FR-058/S1`).
