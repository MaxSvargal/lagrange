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

The organization is known only at binding, so the authority is asked there
(`accounts/FR-060`). A refused binding leaves the person signed in and
unbound, on the organization picker, with the product's message; a person
with another organization can still reach it. Alternative: refuse the
sign-in itself (rejected: it would need an organization before the
person chose one, and would lock a person out of every organization for
one organization's rule).

### D2. Three optional callbacks on the product's one authority

The sign-in rules are optional callbacks on `Lagrange.Accounts.Authority`
(`admit-a-product-with-its-own-access-model`), the product's one access
port, named by the one `identity` `authority` option.
`admit(user, organization)` returns `:admit`, `:change_password` or
`{:refuse, message}`; `judge_password(password, organization)` returns
`:ok` or `{:error, message}`; `idle_after(organization)` returns a
duration or `:never`. An authority that leaves a callback out keeps
today's behaviour for it: admit, accept the password, never idle.
Alternatives: options with fixed values in the declaration (rejected: the
owner sets them per organization, so they are data); a second behaviour
and a second declaration option (rejected by the owner's simplification
review: two access ports for one product).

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

### D7. The journal is the binding telemetry

The platform tells of bindings only through `Lagrange.Accounts.Telemetry`
(`binding` established, refused, and the new `ended` with its reason). A
product keeps its journal by attaching a handler, and the handler rescues
its own errors: `:telemetry` detaches a handler that raises. A lost
journal row is a smaller harm than a person locked out by a journal
fault. A product that needs a complete journal writes the row in
`admit/2`, which fails closed.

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

- `Lagrange.Accounts.Binding.bind/2`: the single place `admit/2` is
  asked; unchanged for products whose authority does not answer it.
- `Lagrange.Accounts.Telemetry`: `binding` events reused; one event,
  `[:lagrange, :accounts, :binding, :ended]` with `reason`, added.
- The session end of `accounts/FR-053`: reused for closure.
- `accounts/FR-025` field messages: reused for password refusals.
- The operator bypass in `Lagrange.Resource.OperatorAccess`: unchanged,
  never asks `admit/2`.
- `Lagrange.Product.Dsl`: one section added beside `identity`.
- `admit-a-product-with-its-own-access-model`: its authority behaviour
  gains the optional sign-in callbacks, so a product names one module
  for who may act and who may enter. A product may answer one without
  the other, since the sign-in callbacks are optional.

## Enforcement

`admit/2` is called from `Binding.bind/2`, the only function that binds
a session (`accounts/FR-050` already requires every path to go through
it), and from a change on each password action. Unlisted methods are
enforced by router generation and by a policy on each method's action. A
test per scenario drives the action or the endpoint, not a page.

## Risks / Trade-offs

- [An authority that refuses every binding locks an organization] → operators
  are never asked and can bind to repair it.
- [Judging a password for every organization is slow for a person in many]
  → `judge_password/2` is called once per organization, which is a handful
  in practice; no cache.
- [Idle end mid-form loses typing] → the return path is kept; unsent form
  state is the page's own concern.

## Deferred

- Recording the address and device of each bound session
  (`accounts/FR-066`, in part): no scenario checks them, and they add
  stored personal data for a list nobody has asked to read yet. A bound
  session records its person, start and last request; address and device
  wait for a scenario that reads them. Cut by the owner's simplification
  review.
- The journal channel `record/1` and its scenario `accounts/FR-063/S2`
  (a raising journal does not block the binding): the telemetry handler
  rescues its own errors (D7), so the platform has no call to guard. Cut
  by the owner's simplification review.

## Choices made while building

- The `sign_in` section's defaults live in `Lagrange.Accounts.SignIn`:
  Spark applies a section's defaults only when the section is written,
  so a product with no section reads `nil` and `SignIn` answers every
  method on and registration open.
- An unlisted method is gated by `LagrangeWeb.Auth.MethodGate` in the
  `:identity_throttle` pipeline rather than by leaving routes out at
  compile time: the product is read at runtime, so a test can switch it
  and the golden route table stays the same. The gate raises
  `Phoenix.Router.NoRouteError`, which is what an unknown path raises.
  Password off also closes the reset pages and the registration page.
- Each method's action refuses through a preparation with
  `AshAuthentication.Errors.AuthenticationFailed`, the strategy's own
  refusal. `sign_in_with_token` counts as the password method.
  Remember-me is not gated: it renews a session one of the listed
  methods started.
- Registration by invitation admits an address any pending invitation
  names, read without a tenant; the invitation is still accepted per
  organization afterwards. The registration panel of the product's
  front door stays reachable from `/?identity=register`, and the
  registration refuses there with "registration is by invitation only"
  on the email field.
- `admit/2` is asked in `Binding.verify/2` and
  `Binding.verify_organizations/2`, after the membership check, so the
  request pipeline and every LiveView mount (through `bind/2`) ask it. A
  refusal keeps `Binding`'s atom vocabulary: `:refused_by_product` or
  `:password_change_required`. The operator bypass is a user with an
  `operator_id`, the studio account.
- Each callback is added with the step that asks it: a declared callback
  nothing calls would mislead a product author.
- With the passkey off, the sign-in form drops its passkey autofill and
  a password sign-in leaves no passkey offer.

- A product refusal ends a bound session the way a lost membership
  does (`accounts/FR-053`), with one difference: the session is unbound
  and the person goes to `/organizations` with the authority's message
  as a flash, instead of a bare 403, so they can pick another
  organization. `Binding.refusal_message/2` asks `admit/2` again for the
  words, so `Binding` keeps atom reasons; the second call is cheap and
  only made on a refusal.
- The platform has no password change page, so `:change_password`
  renders the refusal page with a link to the reset page, which sets a
  new password through the same rules; the binding then completes.

- `judge_password/2` sits on the password change and the reset. A
  registration belongs to no organization yet, so no organization
  judges it; judging it by the organizations whose invitations name
  the address would tell a stranger typing that address that an
  invitation waits for it. An organization joined later does not judge
  the password already set; it can answer `:change_password` from
  `admit/2` instead.
- The change judging the password also runs in an atomic update: it
  reads only the argument and the person's memberships.

- `[:lagrange, :accounts, :binding, :ended]` names the organization the
  session left. A withdrawn membership does not emit it: the session
  keeps its binding and is refused at each request (`accounts/FR-053`),
  so there is no single moment it ended; the refusal event already
  tells it.

- `Lagrange.Accounts.BoundSession` keys a row by the session token's
  `jti` and the organization: a person's two devices are two rows, and a
  switch drops the row in the organization left and writes one in the
  new. The row is written where the binding is written
  (`LagrangeWeb.TenantSession.bind/2`) and, for a session bound before
  this change, on its first request; a sign-out drops it.
- A request is written at most once every 30 seconds, so a page of
  rapid events costs one write. The limit is checked against the last
  written request plus that interval: a session never ends early and
  ends at most 30 seconds late.
- An idle end revokes the session's token, closes the row and tells the
  session's live pages. The request that finds it idle keeps the
  binding (`tenant_id`) and the page (`return_to`) and goes to sign-in,
  so signing in again lands on the same page in the same organization.
  `LagrangeWeb.Plugs.RequireUser` now keeps the page of any GET it
  sends to sign-in, which the idle path then reaches.
- In a live view, an event the person sends and a live navigation count
  as requests; a timer at the deadline checks without counting. A
  reconnect counts as nothing: past the deadline it ends the session
  and goes to sign-in without the page, which the socket does not know
  before its first navigation.
- With no authority, every member manages the organization's sessions,
  as every member does under the platform's other `ProductAllows`
  checks. `ProductAllows` reads the organization from the query's
  context when the read has no `tenant_id` argument.
- The live list drops rows whose token is revoked or expired after the
  read; a session whose token was revoked elsewhere disappears from the
  list without its row being written.
- `change_password` keeps the caller's session only when given its
  token as `session_token`; without it every session ends, as before. It
  still has no actor policy and no page: a product calls it with the
  person's current password.
- `accounts/FR-063/S1` is keyed in
  `lagrange_web_kit` `test/lagrange_web/auth/binding_journal_test.exs`,
  not the kernel path the contract names: the binding is told where the
  web layer writes it (`OrganizationController`), so only a request
  through the router shows both events. SCR-002 option A (owner, 2026-11-05):
  `proposed/contract.yaml` moves the row there, `app: lagrange_web_kit`.
- The isolation kit's actor owns no seeded row and manages no sessions,
  so `BoundSession` is an exception in the kernel's glue; its read case
  runs in `bound_sessions_test.exs` without the per-member policy.

## Open Questions

- Should a failed password attempt for a member appear in an
  organization's journal? The platform cannot attribute it without
  naming the organization to someone who has not signed in. Deferrable:
  the journal of bindings stands without it.
