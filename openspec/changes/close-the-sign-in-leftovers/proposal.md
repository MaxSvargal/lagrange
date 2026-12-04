## Why

`let-a-product-rule-its-members-sign-in` finished its tasks and left five risks in its design notes and in the lane's report of 2026-11-05:

- **An idle live page is ended by the next request, not by its timer.** `LagrangeWeb.Live.SessionHook` arms a timer at the organization's idle deadline, but every test of `accounts/FR-062` ends the session through a request (`idle_session_test.exs`). The fault "the idle check never trips" is caught on the request path and masked on the live path: a page left open on a shared screen keeps showing the organization's data past the limit until someone clicks.
- **A password change has no page and no actor policy.** `:change_password` on `Lagrange.Accounts.User` is called by a product with the person's current password (design of the sign-in change, "It still has no actor policy and no page"). An authority that answers `:change_password` from `admit/2` sends the person to the reset page, which mails a link, although the person is signed in and knows the password.
- **`BoundSession` is an exception in the kernel's isolation glue.** `packages/lagrange_kernel/test/support/isolation.ex:31` excludes it because the kit's actor owns no seeded row; its cross-tenant read case runs in `bound_sessions_test.exs` without the per-member policy. A session list is personal data, and the one resource of the domain the kit does not prove across tenants is the newest.
- **`accounts/FR-063/S1` is graded in a package the contract does not name.** The contract places it at `lagrange_kernel` `test/lagrange/accounts/sign_in_journal_test.exs`; the test is `lagrange_web_kit` `test/lagrange_web/auth/binding_journal_test.exs`. The contract is read-only, so this needs a person.
- **The kernel gained a compile-connected edge.** `mix gatehouse.compile_connected` on `main` (ebcf892d) reports `packages/lagrange_kernel has 47 compile-connected edges > 46: Lagrange.Accounts.User -> Lagrange.Accounts.Locale`, which no change owns.

## What Changes

- **An open page leaves at the idle deadline.** The live session hook's timer ends the session and sends the page to sign-in at the deadline with no request from the person, and a test fails when the timer is not armed.
- **A person changes their own password on a page.** The web kit gains a password page under the signed-in settings. `admit/2`'s `:change_password` sends the person there instead of to the reset mail; reset stays for a forgotten password.
- **Only the person changes their password.** `:change_password` gains an actor policy: the actor is the user being changed. A member, an organization manager and an API token are refused; an operator acts through the operator console's own reset, not this action.
- **`BoundSession` is proven across tenants by the kit.** The isolation glue seeds a row for the kit's actor and drops the exception.
- **The kernel edge is cut or recorded.**
- **A Spec Change Request for `accounts/FR-063/S1`'s test path**, which a person answers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: an open page leaves at the idle deadline (`accounts/FR-067`); only the person changes their password (`accounts/FR-068`).
- `web-shell`: the password page (`web-shell/FR-424`).

## Impact

- `lagrange_kernel`: `Lagrange.Accounts.User` (`:change_password` policy), `test/support/isolation.ex`, `Lagrange.Accounts.Locale` (the edge).
- `lagrange_web_kit`: `LagrangeWeb.Live.SessionHook` (stays in the web kit after `split-the-core-from-the-agent-studio`), a settings page, `LagrangeWeb.Auth.Refusal` for `:password_change_required`.
- `openspec/changes/let-a-product-rule-its-members-sign-in/scr/002-*.md`.
- Products: a product that calls `:change_password` without the person as actor is refused after this change; `mix lagrange.upgrade` names each call site.

## Non-Goals

- Changing the idle limit's semantics, the 30-second write interval, or what counts as a request (`accounts/FR-062`).
- A password page for operators. Operators sign in with passkeys (`operators`).
- Answering the SCR. The person who owns the contract decides.
- Editing the sign-in change's `contract.yaml`.

## Assumptions

- A page the timer ends goes to sign-in with the page remembered, as the request path does; the person lands on the same page after signing in.
- The password page asks for the current password, as the action already requires.
- An authority's `:change_password` answer keeps holding the binding until the new password is set, as today.

## Consumers

- Axonn and Reelsberry: the password page appears in their settings through the web kit; neither calls `:change_password` directly today (to be confirmed by the dry run of task 2.3.2 on each).
- RESHER: takes the page and policy through its pin.

Cost: one timer test, one policy, one LiveView, one seeded row, one compile edge.
Escape hatch: a product that must change a password for someone else uses the reset flow, which mails the person.
