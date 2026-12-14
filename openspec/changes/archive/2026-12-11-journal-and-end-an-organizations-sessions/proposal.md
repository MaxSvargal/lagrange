## Why

RESHER keeps a journal of each organization's sessions and lets an owner act on it: who signed in, from where, when the session ended and why, and ending the sessions of a person who no longer belongs. RESHER's gap analysis of 2026-11-06 (G3, G4) found four places where the platform's sessions do not support that.

- **A session does not say where it came from.** `Lagrange.Accounts.BoundSession` holds the person, the organization, the token's `jti`, the start and the last request, and no client address or user agent. An owner who sees an unknown session cannot tell a colleague's laptop from a stranger.
- **The journal cannot pair a start with its end.** `[:binding, :established]` and `[:binding, :ended]` carry only `user_id` and `tenant_id`; a person with two devices produces two starts and one end that a handler cannot match. A switch into an organization fires no `:established` there at all (`organization_controller.ex:212`), so that organization's journal misses the start.
- **A withdrawal leaves no end in the journal.** Withdrawing a membership halts the person's open live pages in that organization and refuses their next request as not a member, but the bound session row stays in the live list and no `:ended` is emitted, although `accounts/FR-063` lists a withdrawn membership among the reasons a binding ends.
- **A product cannot apply a changed rule to sessions already open.** `admit/2` is asked when a session binds. When the product's answer changes (a role removed, an access window closed), the open sessions run until their next binding; there is no call that ends the ones the product now refuses. The live list also shows sessions past the idle limit until their next request closes them.

## What Changes

- **A session records its client.** A bound session keeps the client address and the user agent it bound from, and the live list shows them.
- **Start and end carry the session.** `[:binding, :established]` fires for every binding, a switch's new organization included, and both it and `[:binding, :ended]` carry `session_id`, the bound session's row id. No token or `jti` is emitted.
- **A withdrawal ends the member's sessions in that organization.** Each row is dropped and an end is emitted with the reason `:membership_withdrawn`. The token is not revoked, so the person keeps their other organizations.
- **A product ends the sessions it no longer admits.** `Lagrange.Accounts.BoundSessions.end_refused/1` asks `admit/2` for each live session of an organization and ends those whose next request would be refused, with the reason `:refused_by_product`.
- **The live list leaves out idle sessions.** A session past the organization's idle limit is not listed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: a session records its client and the journal pairs start and end (`accounts/FR-072`); a withdrawal ends the member's sessions (`accounts/FR-073`); a product ends the sessions it no longer admits and idle sessions are not listed (`accounts/FR-074`).

## Impact

- `lagrange_kernel`: `Lagrange.Accounts.BoundSession` (two attributes, `:record` accepts them, `:live` filters idle rows), `Lagrange.Accounts.BoundSessions` (`bound` takes the client, emits `:established`; `end_refused/1`), `Lagrange.Accounts.Telemetry` (`session_id`, the new reason), `Lagrange.Accounts.Membership` (`:withdraw` ends sessions).
- `lagrange_web_kit`: the tenant session's bind passes the client address and user agent; the organization controller stops emitting `:established` itself.
- Products: a telemetry handler that matches the event's metadata exactly sees one more key.

## Non-Goals

- Storing the journal in the platform. The product keeps it from the events, as `accounts/FR-063` says.
- Geolocating an address or parsing a user agent.
- Ending sessions on a schedule. A product calls `end_refused/1` when its rule changes.
- Changing how idle sessions are closed (`accounts/FR-062`); the list only stops showing them.

## Assumptions

- The client address is resolved as the sign-in throttle resolves it, behind the same trusted proxies, so the journal and the throttle agree on who a client is.
- A row id is not a credential: it cannot sign in or end a session without a member's actor and the organization's policy.
- The halt of open live pages on withdrawal (`BroadcastMembershipChange` and the web kit's membership hook) stays as it is; this change adds the row and the event.

## Consumers

one (incubating)

RESHER is the only product with a session journal today. Axonn and Reelsberry attach no handler to the binding events, and their members see the client columns in the session list through the web kit.

Cost: two attributes, one reason, one function, one event key.
Escape hatch: a product that wants no client data drops the columns from its own session page; one that wants no bulk ending never calls `end_refused/1`.
