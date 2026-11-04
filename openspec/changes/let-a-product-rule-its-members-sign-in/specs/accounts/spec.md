## ADDED Requirements

### Requirement: `accounts/FR-059` — a product lists the sign-in methods it offers, and the rest are off

A product declaration MAY list its sign-in methods (`:password`,
`:passkey`, `:magic_link`) and whether a person may register without an
invitation. A method not listed SHALL be unreachable on every surface:
its routes SHALL answer as an unknown path does, and its actions SHALL
refuse. With no list, all three methods and registration SHALL stay on.

#### Scenario: an unlisted passkey cannot start a session {#accounts/FR-059/S1}
- **GIVEN** a product that lists only `:password`
- **WHEN** a request reaches the passkey sign-in route, or calls the passkey sign-in action
- **THEN** the route answers as an unknown path, the action refuses, and no session starts

#### Scenario: no list keeps every method on {#accounts/FR-059/S2}
- **GIVEN** a product that lists no sign-in methods
- **WHEN** a person signs in with a magic link
- **THEN** a session starts as it does today

#### Scenario: closed registration still admits an invited person {#accounts/FR-059/S3}
- **GIVEN** a product that does not allow registration without an invitation
- **WHEN** a person opens the registration route, and another person accepts an invitation as a new account
- **THEN** the registration route answers as an unknown path, and the invited person's account is created

### Requirement: `accounts/FR-060` — binding to an organization asks the product's sign-in policy

When the product names a sign-in policy, binding a session to an
organization SHALL ask it whether to admit, to require a password change
first, or to refuse with the product's message. A refused binding SHALL
leave the person signed in and unbound, with the message shown. A
password change required SHALL complete the binding only after a new
password the policy accepts. The operator bypass SHALL NOT ask the
policy. When the policy refuses an organization, a session already bound
to it SHALL end at its next request.

#### Scenario: a closed organization refuses a member and admits an operator {#accounts/FR-060/S1}
- **GIVEN** a policy that refuses organization O with the message "Closed for maintenance"
- **WHEN** a member of O binds to O, and then an operator binds to O
- **THEN** the member is unbound and sees the message, and the operator is bound

#### Scenario: an aged password is changed before the binding completes {#accounts/FR-060/S2}
- **GIVEN** a policy that answers `:change_password` for member M of O
- **WHEN** M binds to O
- **THEN** M is shown the password change, is not bound to O until a new password passes, and is bound to O after it does

#### Scenario: closing ends a bound session {#accounts/FR-060/S3}
- **GIVEN** member M's session bound to O, and the policy starts refusing O
- **WHEN** M's session sends its next request
- **THEN** the session is no longer bound to O, and M sees the policy's message

### Requirement: `accounts/FR-061` — a new password is judged by the product for each organization

When the product names a sign-in policy, a new password set by
registration, reset or change SHALL be judged by the policy for each
organization the person belongs to. The first refusal SHALL refuse the
password and SHALL be shown as a message on the password field, and the
stored password SHALL be unchanged.

#### Scenario: a password one organization refuses is not set {#accounts/FR-061/S1}
- **GIVEN** person P in organizations O1 and O2, and a policy that refuses passwords under 12 characters for O2 only
- **WHEN** P changes the password to a 10-character one
- **THEN** the change is refused with the policy's message on the password field, and P's old password still signs in

### Requirement: `accounts/FR-062` — a bound session ends after the organization's idle limit

When the product's sign-in policy gives an organization an idle limit, a
session bound to it SHALL end once no request from the person has
arrived for that long. A request or a LiveView event the person sends
SHALL count; a heartbeat or a server push SHALL NOT. The next request
SHALL go to sign-in and, after it, return to the requested page.

#### Scenario: an idle session ends and returns after sign-in {#accounts/FR-062/S1}
- **GIVEN** organization O with an idle limit of 15 minutes, and member M's session bound to O
- **WHEN** M sends no request for 16 minutes and then opens a page of O
- **THEN** M is sent to sign-in, and after signing in lands on that page

#### Scenario: a heartbeat does not keep a session alive {#accounts/FR-062/S2}
- **GIVEN** the same session with a LiveView open and sending only heartbeats
- **WHEN** 16 minutes pass
- **THEN** the session has ended

### Requirement: `accounts/FR-063` — the product is told of each binding and how it ended

When the product names a sign-in policy, the platform SHALL call it after
each binding, each refused binding and each ended binding, with the
organization, the person and the reason (sign-out, idle, refused by the
policy, withdrawn membership, switch). A binding that ends SHALL emit
`[:lagrange, :accounts, :binding, :ended]` with its reason. A failure in
the call SHALL be logged for operators and SHALL NOT undo the binding.

#### Scenario: an idle end reaches the journal {#accounts/FR-063/S1}
- **GIVEN** a policy that keeps every event it is told of
- **WHEN** member M binds to O and the session ends for idleness
- **THEN** the policy was told of the binding and of its end with reason `idle`, both naming M and O

#### Scenario: a raising journal does not block the binding {#accounts/FR-063/S2}
- **GIVEN** a policy whose journal call raises
- **WHEN** member M binds to O
- **THEN** M is bound to O, and the operator log names the failure
