## ADDED Requirements

### Requirement: `web-shell/FR-435` — the identity surfaces read in the session's language

The submit buttons of the sign-in, registration and reset forms, the flash
that follows a sign-in, a confirmation or a reset, and the organization
picker with its refusals SHALL read in the session's language through the
kit's gettext domain. English stays the source text.

#### Scenario: the forms' buttons in Russian {#web-shell/FR-435/S1}
- **GIVEN** a session whose language is Russian
- **WHEN** the sign-in, registration and reset forms render
- **THEN** their buttons read the Russian translations of "Sign in", "Create account" and "Send instructions"

#### Scenario: the picker in Russian {#web-shell/FR-435/S2}
- **GIVEN** a signed-in person in Russian with two organizations
- **WHEN** the organization picker renders
- **THEN** its heading, the create form's label and its button read in Russian

### Requirement: `web-shell/FR-436` — a password field takes the product's control

`IdentityForm` SHALL render a `:password_adornment` slot inside each password
field's box, given that input's id, and draw nothing there without it. The
control itself, such as a show-password button, is the product's.

#### Scenario: the slot is rendered per password field {#web-shell/FR-436/S1}
- **GIVEN** a parent that passes a `:password_adornment` slot
- **WHEN** the sign-in or registration form renders
- **THEN** the slot renders once per password input, given that input's id, and never for the email input

### Requirement: `web-shell/FR-437` — a confirmed person is offered a passkey by the browser

The first page a person reaches after confirming their address SHALL, when the
browser can create a passkey, open the browser's own passkey prompt, with no
dialog or notice of the kit's. A cancel, a failure or an unsupported browser
SHALL end the offer without a word.

#### Scenario: the offer after confirmation is native {#web-shell/FR-437/S1}
- **GIVEN** a person who has just followed their confirmation link
- **WHEN** the first eligible page renders
- **THEN** it carries the passkey offer's hook in native mode and no visible offer notice

### Requirement: `web-shell/FR-438` — a visitor's language choice is kept

A request carrying `locale=<code>` for a language the platform has SHALL set
a visitor's language for the session, ahead of the browser's header. A signed-in
person's stored language SHALL still decide their pages. A first confirmation
SHALL store the visitor's choice when there is one.

#### Scenario: a visitor chooses Russian {#web-shell/FR-438/S1}
- **GIVEN** a visitor whose browser asks for English
- **WHEN** they open `/?locale=ru` and then `/`
- **THEN** both pages are in Russian

### Requirement: `web-shell/FR-439` — the passkeys page returns to the page it was opened from

The passkeys page SHALL link back to the studio address given as `return_to`
when it is a path under `/workspace/studio`, and to `/workspace/studio`
otherwise.

#### Scenario: the chat it came from {#web-shell/FR-439/S1}
- **WHEN** a person opens `/account/passkeys?return_to=/workspace/studio?project=P%26conversation=C`
- **THEN** its back link is `/workspace/studio?project=P&conversation=C`

#### Scenario: another site is not a destination {#web-shell/FR-439/S2}
- **WHEN** `return_to` is `https://elsewhere.example/` or `//elsewhere.example/`
- **THEN** its back link is `/workspace/studio`
