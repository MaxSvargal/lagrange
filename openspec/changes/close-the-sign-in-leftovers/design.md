## Context

The sign-in change (`let-a-product-rule-its-members-sign-in`) shipped idle limits, bound sessions, the binding journal and password rules. Its design notes name what it left: `:change_password` "still has no actor policy and no page"; `accounts/FR-063/S1` "is keyed in `lagrange_web_kit`"; `BoundSession` "is an exception in the kernel's glue". The lane's report adds that the idle timer's fault is masked and that the kernel's compile-connected count rose by one. Every task of that change is ticked, so these are no one's work until this change.

Facts read on `main` (ebcf892d):

- `LagrangeWeb.Live.SessionHook` (`packages/lagrange_web_kit/lib/lagrange_web/live/session_hook.ex`) arms `{__MODULE__, :idle_due}` at the deadline and, on `{:error, :idle}`, halts with `ended(socket)`.
- `Lagrange.Accounts.User` declares `update :change_password` (`user.ex:345`) and exempts it from `log_out_everywhere` (`:169-177`). `Binding` refuses with `:password_change_required` (`binding.ex:231`).
- The isolation glue lists `{Lagrange.Accounts.BoundSession, "...the kit's actor owns no seeded row..."}` (`test/support/isolation.ex:30-33`).
- `mix gatehouse.compile_connected`: kernel 47 > 46, the new edge `Lagrange.Accounts.User -> Lagrange.Accounts.Locale`.

## Goals / Non-Goals

Goals: each of the five leftovers has an owner, a requirement or task, and an oracle. Non-goals are in the proposal.

## Decisions

### D1. The timer is proven by a page that sends nothing

The new scenario opens a bound live page, sends no event and no request, and advances the session clock past the limit. The page itself must leave for sign-in. The existing request-path tests stay; they prove the plug. Alternative: assert the timer message is scheduled. Rejected: it proves the arming, not that the page leaves, which is what the person sees.

### D2. A page for the signed-in person, reset for the rest

`admit/2`'s `:change_password` sends a signed-in person to the new password page, which asks for the current and the new password and runs `:change_password` with the person as actor and their session token, so the other sessions end and this one stays (`accounts/FR-065`). Reset by mail stays for a forgotten password and is linked from the page. Alternative: keep the reset link only. Rejected: it makes a signed-in person leave for their mailbox to do what they could do in place, and the refusal page already knows who they are.

### D3. The action's actor is the person it changes

The policy on `:change_password` authorizes only when the actor is the record. A product that changes a password for someone else has no path through this action; it uses reset, which proves control of the mailbox. The upgrade step names each product call site so a product learns it at upgrade, not in production.

### D4. The isolation kit seeds a session for its own actor

The glue seeds one `BoundSession` row for the kit's actor in its home tenant, so the kit's cross-tenant read case runs with the per-member policy on. `bound_sessions_test.exs` keeps its own cases. Alternative: keep the exception with a better reason. Rejected: the resource holds per-person data and is the one kernel accounts resource the kit does not prove.

### D5. The compile edge

`Lagrange.Accounts.User -> Lagrange.Accounts.Locale` is cut when the reference can be a name written out (as `ActorPersister`'s `@resource` was in `pay-down-the-ratchet-rows`), or recorded with an owner and an end date when the DSL requires the module at compile time. `platform/FR-064` reports and never fails, so this is a task, not a requirement.

### D6. The SCR is written, not answered

`accounts/FR-063/S1`'s test path is a contract fact. This change writes `scr/002-fr-063-s1-is-graded-in-the-web-kit.md` in the sign-in change with the two options (move the contract row to `lagrange_web_kit`, or add a kernel test that drives the telemetry through `Binding`) and stops there.

## Enforcement

- `accounts/FR-067` by a LiveView test that sends nothing (task 1.1).
- `accounts/FR-068` by the action's policy and a policy test per refused actor; the upgrade step's notice per call site.
- `web-shell/FR-424` by a LiveView test of the page and a refusal-page test.
- The isolation kit's own run over the accounts domain.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `LagrangeWeb.Live.SessionHook` timer | Reused; the change adds its test, not a second timer. |
| `Lagrange.Accounts.BoundSessions.seen/4` | Reused; unchanged. |
| `:change_password` and `JudgePassword` | Reused; a policy is added. |
| `LagrangeWeb.Auth.ResetForm` | Reused as the pattern for the page's form and as the forgotten-password link. |
| `LagrangeWeb.Auth.Refusal` | Reused; `:password_change_required` links the new page. |
| `Lagrange.Product.Upgrade.notice_calls/3` | Reused to name product call sites. |
| `test/support/isolation.ex` seeding | Reused; one more seeded row. |
| Ash `actor_attribute_equals`/`expr(id == ^actor(:id))` | Reused for D3; no custom check. |

## Risks / Trade-offs

- [A product calls `:change_password` from an admin screen] → Refused after this change. The upgrade notice names the line; the product moves to reset.
- [The timer test depends on a fake clock] → It uses the session clock the idle tests already bind, not a sleep.

## Migration Plan

Lagrange first; products take it through `mix lagrange.upgrade`. No data migration. Rollback is a revert.

## Open Questions

None blocking. The SCR's answer may move `accounts/FR-063/S1`'s row; this change does not depend on it.
