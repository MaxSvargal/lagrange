## Context

`let-a-product-rule-its-members-sign-in` added `BoundSession`, the binding events and per-organization idle limits. RESHER's journal of sessions is built on the events and the live list, and its gap analysis of 2026-11-06 (G3, G4) names what is missing.

Facts read on `main` (c30956dd0):

- `BoundSession` attributes: `tenant_id`, `jti`, `started_at`, `last_request_at` (`bound_session.ex:71-87`). `:record` accepts `[:user_id, :jti]`. `:close` takes a reason `one_of: [:idle, :password_changed]` (`:170`) and runs `EndSession`, which revokes the token, broadcasts `:disconnect` and emits `:ended`.
- `:live` sorts by last request and keeps rows whose token is live (`LiveOnly`); it does not consult the idle limit.
- `BoundSessions.bound/4` records the row (`bound_sessions.ex:59`). `[:binding, :established]` is emitted by the web kit's organization controller for a first binding and a re-binding, and a switch emits `:ended :switch` and `:switched` only (`organization_controller.ex:203-215`).
- `Telemetry`'s moduledoc: "No email address, password, token, JWT claim or session identifier reaches these functions" (`telemetry.ex:25`). `@ended_reasons` has no withdrawal (`:134`).
- `Membership`'s `:withdraw` (`membership.ex:229`) records the audit subject, the join exclusion and a `:membership_withdrawn` broadcast that halts the person's open live pages bound to the organization; it touches no `BoundSession` row and emits no `:ended`.
- `Lagrange.Accounts.Binding.verify/2` refuses a non-member with `:not_a_member` and emits no `:ended`.

## Goals / Non-Goals

Goals: an organization's journal can show each session's client and pair its start and end, a withdrawal and a product's changed rule end the sessions they should, and the live list matches what would still sign in. Non-goals are in the proposal.

## Decisions

### D1. The client lives on the row

`client_address` (string, nullable) and `user_agent` (string, nullable, cut to 512 characters) are written by `:record` when the session binds, never updated on a request. The address comes from the web kit's resolver that the throttle uses. Alternative: emit them only in the event. Rejected: the live list, which an owner reads to decide whom to end, would still not show them.

### D2. `session_id` is the row id

The events carry the bound session's row id. The `jti` stays out, because the moduledoc's rule exists so that a handler's store never holds a credential; a row id is not one. The moduledoc's sentence changes from "session identifier" to "token identifier". A switch ends the row in the organization left and creates one in the organization entered, so each organization's journal sees a start and an end with its own id.

### D3. `:established` moves to where the row is written

`BoundSessions.bound` emits `:established` with the new row's id after it records it, for a first binding and for the organization a switch enters. The controller keeps `:switched` and stops emitting `:established`; this follows the moduledoc's own rule that the event "fires where the session is written". A re-binding to the same organization updates the row and emits nothing new.

### D4. A withdrawal drops the rows and keeps the token

`:withdraw` gains an after-action step, `BoundSessions.withdrawn/2`, that drops each of the person's rows in the organization through `:forget` and emits `:ended` with the reason `:membership_withdrawn`, added to `@ended_reasons`. Open live pages already halt on the membership broadcast, and the next request is already refused as not a member, so the token stays: the person keeps their other organizations without a new sign-in. Alternative: close through `:close`, which revokes the token. Rejected: it signs the person out of organizations they still belong to and adds no protection the broadcast and the binding check do not give.

### D5. `end_refused/1` asks what the next request would ask

For each live row of the organization it calls the same `admitted/2` path `Binding` uses. For each row it refuses, it drops the row, tells the session's live pages to leave on the topic `EndSession` uses, and emits `:ended` with `:refused_by_product`. The token stays, as in D4, so the person keeps their other organizations; the next request to this one is refused by `Binding` as today. A raise refuses, as at binding, so the bulk call ends exactly the sessions whose next request would end. A `:change_password` answer ends nothing; the next request holds the binding as today. The call runs as the platform, not as a member, and returns the count it ended.

### D6. Idle rows are filtered, not closed, by the list

`LiveOnly` drops rows past `idle_after/1` plus the request interval, the same test `seen/4` applies. Closing stays with `seen/4` and `due/3`, so a read has no side effect.

## Enforcement

- `accounts/FR-072` by a kernel test that binds with a client, lists and signs out with a telemetry handler attached; a web-kit test that the tenant session passes the client.
- `accounts/FR-073` by a kernel test that withdraws a member with two bound sessions and one in another organization.
- `accounts/FR-074` by a kernel test with a test authority that changes its answer.
- The attributes and the reason are graded by `contract.yaml`.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `EndSession`'s disconnect broadcast | Reused for bulk ending; the token revocation is not. |
| `BoundSession` `:forget` and the membership broadcast | Reused for withdrawal. |
| `Binding.admitted/2` | Reused by `end_refused/1`; no second reading of `admit/2`. |
| `BoundSessions.idle?/3` | Reused by `LiveOnly`. |
| The throttle's client resolver in the web kit | Reused for the address. |
| `Lagrange.Accounts.Telemetry.emit/2` | Reused; one key and one reason. |
| A platform journal table | Rejected; see the proposal's Non-Goals. |

## Risks / Trade-offs

- [The client address is personal data] → It is visible only through `:live`, under the same policy as the rows today, and leaves with the row when the session ends.
- [`end_refused/1` on a large organization] → One `admit/2` call per live session; a product calls it on a rule change, not per request.
- [A handler that pattern-matches the exact metadata map] → Breaks on the new key; named in the upgrade notes.

## Migration Plan

Two nullable columns on `bound_sessions`; existing rows keep `nil`. Lagrange first; products take it through `mix lagrange.upgrade`. Rollback drops the columns.

## Open Questions

None blocking.
