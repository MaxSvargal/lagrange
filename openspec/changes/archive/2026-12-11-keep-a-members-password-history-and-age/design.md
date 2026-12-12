## Context

`let-a-product-rule-its-members-sign-in` gave a product's authority a say over passwords through `judge_password/2` and over binding through `admit/2`. RESHER's gap analysis of 2026-11-06 (G1, G2) found that per-organization history and age rules cannot be built on them, and that two paths set or use a password with no judge.

Facts read on `main` (c30956dd0):

- `Lagrange.Accounts.Authority`: `judge_password(password, organization)` at `authority.ex:61`; `@optional_callbacks admit: 2, judge_password: 2, idle_after: 1` at `:67`.
- `Lagrange.Accounts.User.Changes.JudgePassword` sits on `:change_password` (`user.ex:379`) and `:reset_password_with_token` (`user.ex:738`), asks each membership's organization, and turns the first refusal into a password field error.
- `:register_with_password` (`user.ex:563`) and `:sign_in_with_password` (`user.ex:482`) have no judge. `hashed_password` (`user.ex:208`) is the only password state; there is no set time.
- `Lagrange.Accounts.Binding.admitted/2` maps `admit/2`'s `:change_password` to `:password_change_required`.
- The invitation page stores `/invitations/<id>` as the return path before sign-in (`invitation_controller.ex:58`).

## Goals / Non-Goals

Goals: a product can keep password history and age per organization, a tightened rule reaches existing passwords at the next password sign-in, and registration from an invitation is judged. Non-goals are in the proposal.

## Decisions

### D1. `judge_password/3` beside `judge_password/2`

`judge_password(user | nil, password, organization)` is optional and preferred when exported; `/2` stays for products that need no person. `nil` is the user only at registration. Alternative: replace `/2`. Rejected: it breaks every authority for a parameter most do not need.

### D2. `password_set/2` inside the transaction

`password_set(user, via)` with `via :: :registration | :change | :reset` runs after the hash is written, in the action's transaction, once per set and not per organization: history is the person's, and the product applies it per organization when it judges. Anything but `:ok`, a raise included, rolls the write back with a generic error on the password field. Alternative: a telemetry event after commit. Rejected: a product that misses the event keeps a history with a hole, and the next reuse check passes a password it should refuse.

### D3. Age through `admit/2`, not a new answer

A product that keeps the set time from D2 answers `:change_password` from `admit/2` when the password is too old. No platform clock and no new callback. Alternative: a `max_password_age/1` callback. Rejected: the product already owns the time and the answer.

### D4. The hold lives on the membership

At a password sign-in the platform judges the entered password for each membership. An explicit `{:error, message}` sets `password_held_at` on that `Membership`; `Binding` answers `:password_change_required` for a held membership before it asks `admit/2`. Any successful password set clears every hold of the person. A raise or a malformed answer at sign-in is logged and holds nothing, unlike a set, where it refuses: a broken judge must not lock every member of an organization out. Alternative: let the product record the refusal and answer from `admit/2`. Rejected: `admit/2` never sees the password, so the product would need a second channel from the sign-in action to itself.

### D5. Registration names its invitation

`:register_with_password` takes an optional `invitation_id`. When it names a pending invitation for the same address, `JudgePassword` judges the password against the inviting organization with a `nil` user. The registration form reads the id from the session's return path. An id that names no pending invitation for that address is ignored, so the argument cannot be used to probe invitations.

## Enforcement

- `accounts/FR-069` by kernel tests with a test authority that keeps hashes from `password_set/2` and refuses reuse.
- `accounts/FR-070` by a kernel test that tightens a rule after the password is set and signs in with a password and with a passkey.
- `accounts/FR-071` by a kernel test that registers with and without an invitation.
- The `password_held_at` attribute is graded by `contract.yaml`.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Accounts.User.Changes.JudgePassword` | Reused; gains the user argument and the invitation's organization. |
| `Lagrange.Accounts.Authority` safe-call wrapper | Reused for both new callbacks; a raise is logged as today. |
| `Binding.admitted/2` and `:password_change_required` | Reused; the hold answers the same reason. |
| `LagrangeWeb.Auth.Refusal` and the password page of `close-the-sign-in-leftovers` | Reused; a held person lands on the same page. |
| AshAuthentication `HashPasswordChange` | Reused; `password_set/2` runs after it. |
| A platform history table | Rejected; see the proposal's Non-Goals. |

## Risks / Trade-offs

- [A slow judge slows every password sign-in] → It runs once per membership after the password matched; the product's judge is expected to be a few hash comparisons. No timeout is added; the other authority calls have none either.
- [A person registers outside the link and then accepts] → Their password is judged by the organization at their next password sign-in (D4).
- [Hold and `admit/2` disagree] → The hold is checked first; a product that wants to ignore holds returns `:ok` from the judge at sign-in.

## Migration Plan

One nullable column on `memberships`. Lagrange first; products take it through `mix lagrange.upgrade`. Rollback drops the column; no data is lost because a hold is recomputed at the next sign-in.

## Open Questions

None blocking.
