## ADDED Requirements

### Requirement: `platform/FR-344` - `mail` and `sms` are catalog items, and a text with no provider is recorded and not sent

`lagrange_hosting` SHALL declare `mail` and `sms` items of `kind:
integration`. An environment of a project with the `sms` item SHALL
receive `SMS_URL` and `SMS_TOKEN`. A text posted there SHALL be
validated as the kernel's `:sms` direction validates it. With no active
`:sms` connection for the project's organization, the text SHALL be
recorded with outcome `not_sent` and the reason that no SMS provider is
connected, and no request SHALL leave the platform. With one, the text
SHALL be delivered through it.

#### Scenario: the catalog lists both items {#platform/FR-344/S1}
- **WHEN** a product reads the item declarations of its installed packages
- **THEN** `mail` and `sms` are listed with `kind: integration`

#### Scenario: a text with no provider is recorded only {#platform/FR-344/S2}
- **GIVEN** a project with the `sms` item and no `:sms` connection
- **WHEN** the application posts `{to: "+15550100", text: "Your order is ready"}` with its token
- **THEN** the answer is 202 and one outcome row reads `not_sent` with the reason
- **AND** no outside request is made

#### Scenario: an invalid text is refused with the direction's reason {#platform/FR-344/S3}
- **WHEN** the application posts a text with an empty phone
- **THEN** the answer is 422 naming "an SMS names no phone", and no row is written
