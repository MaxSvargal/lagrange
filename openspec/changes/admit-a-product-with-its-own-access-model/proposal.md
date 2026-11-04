## Why

The platform's accounts have one access rule: "a user is a member or is
not, and any member may act" (`Lagrange.Accounts.Membership`, moduledoc,
`accounts/membership.ex:5-6` in `lagrange_kernel`). Every member action the
platform owns admits any member through one check,
`Lagrange.Accounts.Checks.ActorIsOrganizationMember`, or its sibling for a
membership's own organization:

- inviting an address (`Lagrange.Accounts.Invitation`, `policy action(:invite)`);
- withdrawing a membership (`Lagrange.Accounts.Membership`, `policy action(:withdraw)`);
- claiming or releasing an email domain for joining (`Lagrange.Accounts.EmailDomainClaim`);
- reading the organization's members, invitations and audit events.

`accounts/FR-047` asks the same of every product. That is right for the app
builder and wrong for an accounting product (RESHER), where a cashier must
not invite the owner's accountant, withdraw the owner or let anyone with a
company email domain join the books. RESHER keeps its own roles and
permissions in its own resources and policies. Today it can refuse its own
actions by role but cannot narrow the platform's: the cashier is refused a
refund and can still invite a stranger into the company.

The rule this breaks is the one the platform may refuse for: a hole in
access, and through domain joining, a hole in tenant isolation.

## What Changes

- **An authority port in the product declaration.** A product may name an
  authority module. Each platform member action that today admits any
  member also asks the authority whether this actor may run this action on
  this organization (and on this target, for a withdrawal). With no
  authority, nothing changes.
- **The product learns of every grant in the grant's transaction.** When a
  membership is granted by creating an organization, accepting an
  invitation or joining through a claimed domain, the authority is told
  inside the grant's transaction, so the product writes its own role row
  with it. A failure there rolls the grant back.
- **Fail closed.** An authority that raises, times out or answers anything
  but `true` refuses the action, with a field-free message.

Already in the platform, recorded here and not changed:

- per-tenant fairness of background work: `Lagrange.Tenancy.FairEngine`
  ranks jobs per tenant at fetch (`tenancy/FR-020`) and extensions declare
  their queues (`platform/FR-072`);
- the organization is the tenant (`Lagrange.Accounts.Organization` over
  `Lagrange.Tenancy.Tenant`, `accounts/FR-047`, `FR-048`).

## Non-Goals

- Roles, permissions or a permission editor in the platform. They stay in
  the product until a second product needs the same shape.
- Changing platform operator roles (`accounts/FR-020`, `FR-021`).
- Gating `lagrange_billing` actions through the authority.
- Renaming the organization. A product calls its tenant by its own word
  in its own pages; the platform keeps `organization`.
- History, attachments, custom fields and labels as platform mechanisms.
  They stay in the product until a second product needs them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: adds `accounts/FR-056` (member actions ask the product's
  authority), `accounts/FR-057` (the authority fails closed) and
  `accounts/FR-058` (the product is told of a grant in its transaction).

## Impact

The kernel's accounts gain one behaviour, one policy check that wraps the
existing member checks, and one change on the grant paths; the product
declaration gains one option. A product without an authority sees no
difference. A product with its own roles maps them onto the platform's
member actions through its authority.

## Consumers

one (incubating)

RESHER is the only product with its own access model today. Its authority
module answers from its roles and permissions; the app builder declares
none.

Cost: one behaviour with two callbacks, one check, one change, one product option.
Escape hatch: declare no authority, and every member may act as today.
