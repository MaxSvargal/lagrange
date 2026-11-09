## Why

RESHER lets an organization's administrator withdraw an invitation before it is used, gives the invited person the access groups and name the invitation carried, and keeps an organization from losing its last administrator. RESHER's gap analysis of 2026-11-06 (G5, G6) found that none of the three can be built on the platform's invitation and membership actions.

- **An invitation cannot be revoked.** `Lagrange.Accounts.Invitation` has `:invite`, `:reissue`, `:resend` and `:accept`, and its moduledoc says "There is no `:destroy` and no general `:update`". `accounts/FR-023` already says a revoked invitation is not resendable, but nothing revokes one. An invitation sent to the wrong address stays acceptable until it expires.
- **A grant does not say which invitation it came from.** Acceptance grants the membership with the context `granted_via: :invitation` and no invitation id, so `granted/3` must look the invitation up by address, organization and acceptance time to apply what the product stored with it.
- **A product cannot guard a withdrawal against its own invariants.** A member's own withdrawal never asks the authority (`accounts/FR-056/S3`), and a withdrawal by another member asks `allow?/4` before the transaction, outside the lock that would make "not the last administrator" hold when two administrators leave at once.

## What Changes

- **A member revokes a pending invitation.** A new `:revoke` action on `Invitation`, under the same policy as `:invite`, marks it revoked. A revoked invitation is not pending, is refused on acceptance with its own reason, and is not resendable.
- **A grant names its invitation.** Acceptance puts the invitation id into the grant's context, and `Lagrange.Accounts.Authority` gains a function that reads it from the changeset `granted/3` receives.
- **A product guards a withdrawal.** An optional `withdrawing/2` callback is asked with the membership and the acting person inside the withdrawal's transaction, for every withdrawal by a person, their own included. Anything but `:ok` refuses and the membership stays.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: a member revokes a pending invitation (`accounts/FR-075`); a grant names its invitation (`accounts/FR-076`); a product guards a withdrawal (`accounts/FR-077`).

## Impact

- `lagrange_kernel`: `Lagrange.Accounts.Invitation` (`revoked_at`, `:revoke`, the pending reads, `Acceptable`, `Resendable`, `ArbitrateSingleUse`, `GrantMembership`, `Refused`), `Lagrange.Accounts.Authority` (`withdrawing/2`, the invitation id reader), `Lagrange.Accounts.Membership` (`:withdraw` asks the guard), `Lagrange.Accounts` (a code interface for `:revoke`).
- Products: none must change. An authority that does not export `withdrawing/2` withdraws as today.

## Non-Goals

- An invitations page in the web kit. Products list pending invitations on their own pages today; each adds a revoke control there.
- Deleting an invitation. A revoked invitation stays as a record of what was sent.
- Asking the guard for a withdrawal the platform makes itself (an organization's offboarding) or an operator makes. Those act on the organization, not within it.
- Changing `allow?/4` or `accounts/FR-056/S3`: a member the product's access model refuses can still leave, unless the product's own invariant guard refuses that withdrawal.

## Assumptions

- `:revoke` is a member's act like `:invite`, decided by the product's access model through `allow?/4` with the action `:revoke`; an operator can revoke through the operator bypass.
- A revoked invitation keeps its expiry, so the expiry sweep and the reports see it as before.
- `withdrawing/2` runs inside the transaction so a product can take a lock or count members there; it is asked after the platform's policy admitted the withdrawal.

## Consumers

one (incubating)

RESHER is the only product that revokes invitations, stores extras with them and guards its last administrator today. Axonn and Reelsberry call none of the new functions and export no `withdrawing/2`, so they see no change.

Cost: one attribute, one action, one optional callback, one reader function, one refusal reason.
Escape hatch: a product that never calls `:revoke` and exports no `withdrawing/2` behaves as today.
