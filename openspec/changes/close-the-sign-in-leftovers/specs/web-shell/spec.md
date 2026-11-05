## ADDED Requirements

### Requirement: `web-shell/FR-424` - a signed-in person changes their password in place

The web kit SHALL offer a signed-in person a page that changes their password with the current and a new password, keeping the person's current session and ending their other sessions. When the product's authority answers `:change_password` for an organization, the refusal SHALL send the person to that page, and after the new password is set the binding SHALL complete without a new sign-in. The page SHALL link the reset flow for a forgotten password.

#### Scenario: the authority asks for a new password {#web-shell/FR-424/S1}
- **GIVEN** an authority that answers `:change_password` for member M of organization O
- **WHEN** M opens a page of O
- **THEN** M is sent to the password page, and after setting a password the rules accept, lands on the page of O asked for, bound to O

#### Scenario: a password the rules refuse {#web-shell/FR-424/S2}
- **GIVEN** the password page and organization rules that refuse the new password
- **WHEN** M submits it
- **THEN** the page shows the rule's message, the password is unchanged, and M stays signed in
