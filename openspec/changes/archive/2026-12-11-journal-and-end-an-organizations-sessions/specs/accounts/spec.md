## ADDED Requirements

### Requirement: `accounts/FR-072` - a session records its client and its start and end carry it

A bound session SHALL record the client address and the user agent it bound from, and an organization's live session list SHALL show them. The binding's start and end events SHALL carry the bound session's row id as `session_id`, and a start SHALL be emitted for every binding to an organization, the organization a switch enters included. No token or token identifier SHALL be emitted.

#### Scenario: an owner sees where a session came from {#accounts/FR-072/S1}
- **GIVEN** member M of organization O whose browser at 203.0.113.7 sends the user agent "Firefox/140" through the trusted proxy
- **WHEN** M binds O and the owner of O lists O's live sessions
- **THEN** M's session shows 203.0.113.7 and "Firefox/140"

#### Scenario: a journal pairs a start with its end {#accounts/FR-072/S2}
- **GIVEN** a handler on the binding events and member M bound to O on two devices
- **WHEN** M signs out on the second device
- **THEN** the handler saw two starts with different `session_id` values and one end whose `session_id` is the second start's, with the reason `:sign_out` and no token in any event

#### Scenario: a switch starts a session in the organization entered {#accounts/FR-072/S3}
- **GIVEN** a handler on the binding events and member M of O and Q, bound to O
- **WHEN** M switches to Q
- **THEN** the handler saw an end in O with the reason `:switch` and a start in Q with a new `session_id`

### Requirement: `accounts/FR-073` - a withdrawal ends the member's sessions in that organization

Withdrawing a membership SHALL end every session of that person bound to that organization at once: it leaves the organization's live session list, its open pages leave, and an end with the reason `:membership_withdrawn` is emitted for each. Sessions bound to other organizations SHALL be untouched, and the person SHALL NOT be signed out.

#### Scenario: a dismissed member's open pages {#accounts/FR-073/S1}
- **GIVEN** member M bound to organization O on two devices, one with a live page open
- **WHEN** the owner of O withdraws M's membership
- **THEN** the live page leaves at once, O's live session list no longer shows M, and two ends with the reason `:membership_withdrawn` are emitted

#### Scenario: another organization's session {#accounts/FR-073/S2}
- **GIVEN** member M bound to O on one device and to organization Q on another
- **WHEN** the owner of O withdraws M's membership in O
- **THEN** M's session in Q still serves requests, and M's device that was bound to O can bind Q without signing in again

### Requirement: `accounts/FR-074` - a product ends the sessions it no longer admits, and idle sessions are not listed

A product SHALL be able to end, in one call, every session bound to an organization whose next request its authority would refuse; each is ended with the reason `:refused_by_product`, and a session the authority holds for a password change SHALL be left open. An organization's live session list SHALL leave out sessions past the organization's idle limit.

#### Scenario: a changed rule reaches open sessions {#accounts/FR-074/S1}
- **GIVEN** members M, N and P bound to organization O, and O's authority now answering `{:refuse, "access closed"}` for M, `:change_password` for N and `:admit` for P
- **WHEN** the product ends O's refused sessions
- **THEN** M's session is ended with the reason `:refused_by_product`, and N's and P's sessions are still open

#### Scenario: an idle session is not listed {#accounts/FR-074/S2}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M whose last request was 20 minutes ago
- **WHEN** the owner of O lists O's live sessions
- **THEN** M's session is not in the list
