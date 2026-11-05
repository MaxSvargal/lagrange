## Context

`admit-a-product-with-its-own-access-model` gave a product's authority `allow?/4` over member actions and `granted/3` inside a grant. RESHER's gap analysis of 2026-11-06 (G5, G6) names two places those hooks do not reach.

Facts read on `main` (c30956dd0):

- `Invitation` actions: `:pending_for_email` and `:pending_for_tenant` filter `is_nil(accepted_at) and expires_at > now()` (`invitation.ex:193`, `:207`); `:invite` (`:218`) under `ProductAllows` with `ActorIsOrganizationMember`; `:resend` (`:240`) validated by `Resendable`; `:accept` (`:256`) with `Acceptable` (first match wins: already accepted, superseded, expired, the organization's state), `ArbitrateSingleUse` (`UPDATE ... WHERE accepted_at IS NULL`), `GrantMembership` and `ClearJoinExclusion`.
- `GrantMembership` grants with `context: %{granted_via: :invitation}` (`grant_membership.ex:49`); `Membership.Changes.TellAuthority` passes `granted_via` to `granted/3`.
- `Membership`'s `:withdraw` (`membership.ex:229`) has no authority call inside it. `ProductAllows` admits the actor's own withdrawal without asking (`product_allows.ex:36`), and asks `allow?/4` for any other withdrawal before the action runs.
- `accounts/FR-023`: "An accepted, revoked or expired invitation SHALL NOT be resendable."

## Goals / Non-Goals

Goals: an organization can withdraw an invitation before it is used, a product applies an invitation's own data at the grant without a lookup, and a product can keep an invariant across withdrawals. Non-goals are in the proposal.

## Decisions

### D1. `revoked_at`, not a state machine

A nullable `revoked_at` beside `accepted_at`. The resource has no state attribute today, and its states are already derived from timestamps (accepted, superseded, expired). Alternative: an `ash_state_machine` status. Rejected for this change: it would rewrite every read and the arbiter for one new state; a later change can introduce it for all four.

### D2. The arbiter covers revocation

`:revoke` is an update with `UPDATE ... WHERE accepted_at IS NULL AND revoked_at IS NULL`, and `ArbitrateSingleUse` gains `AND revoked_at IS NULL`. A revoke and an acceptance that race end with exactly one of them applied. `Acceptable` reports `:revoked` after `:already_accepted` and before `:superseded`. The pending reads and `Resendable` exclude revoked rows.

### D3. The invitation id in the grant context

`GrantMembership` passes `%{granted_via: :invitation, invitation_id: id}`. `Authority.invitation_id(changeset)` returns it or `nil`, so a product does not depend on the context key's name. Alternative: a fourth argument to `granted/3`. Rejected: it breaks every authority for a value only the invitation path has.

### D4. `withdrawing/2` inside the transaction

`:withdraw` gains a change that, before the destroy and inside its transaction, asks `withdrawing(membership, actor)` when the actor is a person. `:ok` continues; anything else, a raise included, refuses with the product's message or a generic one, and is logged. It is asked for one's own withdrawal too, because the invariant ("the organization keeps an administrator") does not depend on who acts. It is not asked when the actor is the platform or an operator. Alternative: ask `allow?/4` for one's own withdrawal. Rejected: `allow?/4` is the access model, and `accounts/FR-056/S3` keeps a person the access model refuses able to leave; the guard is a separate, opt-in invariant.

## Enforcement

- `accounts/FR-075` by a kernel test of revoke, accept, resend and the pending reads, and a policy test for a member the product refuses.
- `accounts/FR-076` by a kernel test with a test authority that records what `granted/3` reads.
- `accounts/FR-077` by a kernel test with a test authority that refuses the last administrator's withdrawal.
- The attribute and the action are graded by `contract.yaml`.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Invitation.Refused` and `Acceptable` | Reused; one reason. |
| `ArbitrateSingleUse` | Reused; one more clause. |
| `ProductAllows` with `ActorIsOrganizationMember` | Reused as `:revoke`'s policy. |
| `Membership.Changes.TellAuthority` | Reused as the pattern for the guard's change. |
| `Authority`'s safe call and logging | Reused for `withdrawing/2`. |
| `ash_state_machine` | Not used here; see D1. |

## Risks / Trade-offs

- [A product's guard refuses every withdrawal] → Operators and offboarding still withdraw; the refusal message names the product's reason.
- [A revoked invitation still in a person's mail] → The link opens the invitation page, which shows the refusal reason.

## Migration Plan

One nullable column on `invitations`; existing rows keep `nil`. Lagrange first; products take it through `mix lagrange.upgrade`. Rollback drops the column.

## Open Questions

None blocking.
