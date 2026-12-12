## ADDED Requirements

### Requirement: `accounts/FR-067` - an open page leaves at the idle deadline

A live page of a session bound to an organization with an idle limit SHALL end the session and leave for sign-in when the deadline passes with no request from the person, without waiting for a request or an event. The person SHALL return to that page after signing in.

#### Scenario: a page left open on a shared screen {#accounts/FR-067/S1}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M's live page of O, connected, sending only heartbeats
- **WHEN** 16 minutes pass on the session clock and M sends nothing
- **THEN** the page leaves for sign-in with the page remembered, M's session token is revoked, and no request from M was needed

#### Scenario: an event moves the deadline {#accounts/FR-067/S2}
- **GIVEN** the same page
- **WHEN** M sends an event at minute 10 and nothing after it
- **THEN** the page is still open at minute 16 and leaves at minute 25

### Requirement: `accounts/FR-068` - only the person changes their own password

`:change_password` SHALL succeed only when the actor is the person whose password it changes. Any other actor, including another member, an organization's manager and an API token, SHALL be refused and the password SHALL stay as it was.

#### Scenario: the person changes it {#accounts/FR-068/S1}
- **GIVEN** person P signed in, with the current password
- **WHEN** P runs `:change_password` as actor for P with the current and a new password
- **THEN** the new password is set

#### Scenario: someone else tries {#accounts/FR-068/S2}
- **GIVEN** person Q, a manager of P's organization, holding P's current password
- **WHEN** Q runs `:change_password` on P as actor Q
- **THEN** the call is refused as forbidden and P's password is unchanged
