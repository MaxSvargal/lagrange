## Context

See proposal.md, Why. A person signs in once as a user, then binds the
session to an organization (`Lagrange.Accounts.Binding.bind/2`); a user
may belong to several. Every per-organization rule therefore has two
moments: sign-in, where no organization is known, and binding, where one
is. `accounts/FR-053` already ends an open session when its membership is
withdrawn, which is the shape a closure and an idle end reuse.

## Goals / Non-Goals

Goal: a product enforces its own password, idle and closure rules per
organization, and no platform path reaches a bound session around them.
Non-goal: the platform storing or drawing any of those rules.

## Decisions

### D1. Rules apply at binding, not at sign-in

The organization is known only at binding, so the policy is asked there
(`accounts/FR-060`). A refused binding leaves the person signed in and
unbound, on the organization picker, with the product's message; a person
with another organization can still reach it. Alternative: refuse the
sign-in itself (rejected: it would need an organization before the
person chose one, and would lock a person out of every organization for
one organization's rule).

### D2. One policy behaviour with four callbacks

`admit(user, organization)` returns `:admit`, `:change_password` or
`{:refuse, message}`; `judge_password(password, organization)` returns
`:ok` or `{:error, message}`; `idle_after(organization)` returns a
duration or `:never`; `record(event)` takes a binding event. One module
keeps a product's sign-in rules in one place. Alternatives: options with
fixed values in the declaration (rejected: the owner sets them per
organization, so they are data); telemetry handlers for the journal
(rejected for `record/1` because a raising handler is silently detached).

### D3. A new password is judged for every organization the person belongs to

A password belongs to the user, not the organization. A new one (on
registration by invitation, reset or change) is judged against each of
the person's organizations, and the first refusal is shown as a message
on the password field (`accounts/FR-025` shape). A tightened policy does
not judge stored passwords; `admit/2` answers `:change_password` at the
next binding, and the binding completes only after a change that passes.

### D4. A closure is a refusal plus an end

Closing an organization for maintenance is `admit/2` answering
`{:refuse, message}` for non-operators. Sessions already bound end at
their next request by the same path that ends a withdrawn member's
session (`accounts/FR-053`): the product asks the platform to end the
organization's bound sessions. The operator bypass is not asked, so
operators still bind.

### D5. Idle is measured from the person's own requests

A bound session records the time of the person's last request; a
LiveView event the person sends counts, a heartbeat or a server push
does not. Past `idle_after/1`, the session ends and the next request goes
to sign-in with its return path kept (`accounts/FR-015` destination).

### D6. Unlisted methods are off, not hidden

A method missing from `methods` has its routes left out of the router and
its actions refuse with an actor, so a hand-built request cannot reach
it. With no `sign_in` section the default list is all three methods and
registration open, which is today's behaviour.

### D7. The journal call does not refuse a sign-in

`record/1` runs after the binding event; a raise or a timeout is logged
for operators and does not undo the binding. Assumption: a lost journal
row is a smaller harm than a person locked out by a journal fault. A
product that needs a complete journal writes the row in `admit/2`, which
fails closed.

### D8. Three account rules the consumer stated

The incubating consumer's own requirements, compared with the platform
on 2026-11-04, left three without a platform requirement. A refused
sign-in already gives one answer (`LagrangeWeb.Auth.Refusal.incorrect/0`)
but nothing promises it, so a change could break it unnoticed:
`accounts/FR-064` states it. `change_password` ends every session the
account held, the caller's among them; the consumer keeps the caller's,
because signing out the person who just proved the current password
punishes the safe act: `accounts/FR-065`. No member can see or end
another member's session today; `accounts/FR-066` adds it, with the
product's access model deciding who manages, and reuses the
`accounts/FR-053` end so an ended session's live pages close at once.
Alternative for `FR-066`: leave it to the product over telemetry
(rejected: only the platform holds the session tokens, and a product
list would not end anything).

## Reuse record

- `Lagrange.Accounts.Binding.bind/2`: the single place the policy is
  asked; unchanged for products without a policy.
- `Lagrange.Accounts.Telemetry`: `binding` events reused; one event,
  `[:lagrange, :accounts, :binding, :ended]` with `reason`, added.
- The session end of `accounts/FR-053`: reused for closure.
- `accounts/FR-025` field messages: reused for password refusals.
- The operator bypass in `Lagrange.Resource.OperatorAccess`: unchanged,
  never asks the policy.
- `Lagrange.Product.Dsl`: one section added beside `identity`.
- `admit-a-product-with-its-own-access-model`: examined; its authority
  answers who may run member actions, this policy answers who may enter.
  Kept separate because a product may want one without the other.

## Enforcement

The policy is called from `Binding.bind/2`, the only function that binds
a session (`accounts/FR-050` already requires every path to go through
it), and from a change on each password action. Unlisted methods are
enforced by router generation and by a policy on each method's action. A
test per scenario drives the action or the endpoint, not a page.

## Risks / Trade-offs

- [A policy that refuses every binding locks an organization] → operators
  are never asked and can bind to repair it.
- [Judging a password for every organization is slow for a person in many]
  → `judge_password/2` is called once per organization, which is a handful
  in practice; no cache.
- [Idle end mid-form loses typing] → the return path is kept; unsent form
  state is the page's own concern.

## Open Questions

- Should a failed password attempt for a member appear in an
  organization's journal? The platform cannot attribute it without
  naming the organization to someone who has not signed in. Deferrable:
  the journal of bindings stands without it.
