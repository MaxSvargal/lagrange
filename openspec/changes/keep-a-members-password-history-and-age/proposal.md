## Why

RESHER asks each organization's rules for a password: a minimum length, no reuse of the last few passwords, and a maximum age after which the person must set a new one. The authority of `let-a-product-rule-its-members-sign-in` covers only the first.

- **The judge cannot see who is setting the password.** `judge_password/2` receives the password and the organization (`authority.ex:61`). A product cannot compare it with the person's earlier passwords, so "not one of the last three" has no place to live.
- **Nothing tells the product that a password was set.** `Lagrange.Accounts.User` keeps one `hashed_password` (`user.ex:208`) and no time it was set. A product that wants history or age has no hook to record either, so `admit/2`'s `:change_password` answer cannot be driven by age.
- **A password set before a rule tightened is never judged again.** The judge sits on `:change_password` and `:reset_password_with_token` only (`JudgePassword`'s moduledoc); `:sign_in_with_password` asks nothing. An organization that raises its minimum from 8 to 12 keeps every 8-character password until each person chooses to change it.
- **Registration through an invitation is judged by nobody.** `:register_with_password` has no `JudgePassword` ("a registration belongs to no organization yet, so none judges it"), although the person registering from an invitation link is about to join a known organization whose rules then never see the password they chose.

## What Changes

- **The judge sees the person.** An optional `judge_password/3` receives the user (or `nil` before the account exists), the password and the organization, and is asked in preference to `judge_password/2` when the authority exports it.
- **The product is told when a password is set.** An optional `password_set/2` is asked with the user and how the password was set (`:registration`, `:change` or `:reset`) inside the same transaction, after the new hash is written. Anything but `:ok` rolls the write back. A product keeps its own history and age from it.
- **A password sign-in is judged.** On a sign-in with a password, the entered password is judged for each organization the person belongs to. An explicit refusal holds that organization's binding as `:password_change_required` until a new password is set; a raise or a malformed answer at sign-in is logged and holds nothing. A passkey sign-in judges nothing.
- **Registration from an invitation is judged by the inviting organization.** `:register_with_password` takes an optional invitation, and the registration form passes it when the person arrived from an invitation link.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: the judge sees the person and the product is told when a password is set (`accounts/FR-069`); a password sign-in is judged (`accounts/FR-070`); registration from an invitation is judged (`accounts/FR-071`).

## Impact

- `lagrange_kernel`: `Lagrange.Accounts.Authority` (two optional callbacks), `Lagrange.Accounts.User` (`JudgePassword` on registration, a set notice on registration, change and reset, a judge on password sign-in), `Lagrange.Accounts.Membership` (a hold attribute and its migration), `Lagrange.Accounts.Binding` (reads the hold).
- `lagrange_web_kit`: the registration form carries the invitation from the return path; the refusal page already handles `:password_change_required`.
- Products: none must change. An authority that exports only `judge_password/2` behaves as today on change and reset, and is now also asked on password sign-in and on registration from an invitation.

## Non-Goals

- Storing password history or set times in the platform. The product keeps them; the platform tells it when a password is set.
- A platform-wide password policy. The rules stay the product's, per organization.
- Judging the single local identity of a self-contained deployment (`:establish_local_identity`); it belongs to no organization.
- Judging a passkey or an SSO sign-in. Neither carries a password.
- Changing the minimum length of 8 that the actions declare.

## Assumptions

- A product compares a candidate with its stored hashes using the same hash provider the platform uses; the platform passes the user with the new `hashed_password` loaded to `password_set/2`.
- A hold recorded at sign-in is cleared by any later successful password set, across all of the person's organizations, because the new password was judged by each when it was set.
- The registration form can read the invitation from the session's return path: the invitation page stores `/invitations/<id>` there before it sends a signed-out person to sign in.

## Consumers

one (incubating)

RESHER is the only product with per-organization password history and age today. Axonn and Reelsberry declare no authority with `judge_password`, so they see no change.

Cost: two optional callbacks, one attribute on `Membership`, one optional argument on registration, one judge on password sign-in.
Escape hatch: export neither new callback, and passwords are judged as today; return `:ok` from the judge at sign-in to opt out of holds.
