## ADDED Requirements

### Requirement: `web-shell/FR-416` — the kit ships no Axonn name or word

No file under `packages/lagrange_web_kit/lib` SHALL name `axonn`, outside
the allowlisted persisted reads: the old known-device cookie, the old
serving path and the stored narration tool name. The kit's browser events
SHALL be named `lagrange:<name>` and its response headers
`x-lagrange-<name>`. The kit's catalogues SHALL hold no msgid that Axonn
took. A narration call SHALL be offered under the product's name, and a
stored call under the old name SHALL still read as narration.

#### Scenario: the old-names rule finds nothing in the kit {#web-shell/FR-416/S1}
- **WHEN** the `old_names` rule of `source_rules` reads `packages/lagrange_web_kit`
- **THEN** it reports no finding
- **AND** the allowlist's rows for the kit cover only the cookie, the serving path and the narration tool name

#### Scenario: the kit's events and headers carry its name {#web-shell/FR-416/S2}
- **WHEN** a kit dialog opens on mount, and an organization binding is refused
- **THEN** the dialog dispatches `lagrange:show-modal`, and the refusal carries `x-lagrange-binding-error`

#### Scenario: the moved words are gone from the catalogues {#web-shell/FR-416/S3}
- **WHEN** the kit's catalogues are extracted
- **THEN** none holds "Planning the designs", "Check that the app builds" or "Build the app"

#### Scenario: a stored narration under the old name still reads as narration {#web-shell/FR-416/S4}
- **WHEN** the configured product is named `Fixture`, and the transcript draws a stored `mcp__axonn__say` call and a new `mcp__fixture__say` call
- **THEN** both are drawn as the sentences they said, not as tool rows

### Requirement: `web-shell/FR-417` — the upgrade moves a product onto the kit's event and header names

`mix lagrange_web_kit.upgrade <from> <to>` across the ref that renames them
SHALL rewrite each kit event `axonn:<name>` to `lagrange:<name>`, and each
kit header `x-axonn-<name>` to `x-lagrange-<name>`, and the serving path
`/_axonn/serving` to `/_lagrange/serving`, in the product's `lib`, `assets`,
`dev`, `test` and `ops/caddy` sources. It SHALL leave every other `axonn:`
name, and the product's own cookie names, as they are. `mix lagrange.upgrade` SHALL run it.

#### Scenario: the kit's names are rewritten {#web-shell/FR-417/S1}
- **WHEN** a product's `events.js` listens for `axonn:show-modal` and a test asserts `x-axonn-binding-error`, and the upgrade runs across the renaming ref
- **THEN** they read `lagrange:show-modal` and `x-lagrange-binding-error`

#### Scenario: a product's own event is left alone {#web-shell/FR-417/S2}
- **WHEN** the same product pushes `axonn:hand-back`
- **THEN** it still reads `axonn:hand-back` after the upgrade

#### Scenario: the edge's health check moves to the platform's path {#web-shell/FR-417/S4}
- **WHEN** a product's `ops/caddy/Caddyfile` says `health_uri /_axonn/serving`, a test gets `/_axonn/serving`, a test reads the cookie `_axonn_passkey`, and the upgrade runs across the renaming ref
- **THEN** the Caddyfile says `health_uri /_lagrange/serving`, the test gets `/_lagrange/serving`, and the cookie test is unchanged

#### Scenario: a second run changes nothing {#web-shell/FR-417/S3}
- **WHEN** the upgrade runs again over the rewritten product
- **THEN** it writes no file
