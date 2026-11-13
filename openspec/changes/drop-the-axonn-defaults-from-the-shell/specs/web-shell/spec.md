## MODIFIED Requirements

### Requirement: `web-shell/FR-418` — a product words its own tool calls

The transcript SHALL draw the sentence the configured transcript host's
`tool_wording/2` gives for a tool call. When the host gives `nil` or does
not implement the callback, it SHALL draw the kit's harness sentence. That
sentence is the call's own description when the call carries one. Otherwise
it names the tool's kind and the file's base name, never what the file or
command means in a product's project.

#### Scenario: the host's words win {#web-shell/FR-418/S1}
- **WHEN** a host's `tool_wording/2` answers `"Checked the pricing page"` for a `Read` call
- **THEN** the transcript row reads "Checked the pricing page"

#### Scenario: a host without the callback gets the harness sentence {#web-shell/FR-418/S2}
- **WHEN** the host does not implement `tool_wording/2` and the transcript draws a `Bash` call of `mix compile` with no description, then a `Read` call of `lib/app_web/router.ex`
- **THEN** the rows read "Run a command" and "Check router.ex"
- **AND** neither reads "Check that the app builds" nor "the app's pages list"

#### Scenario: a nil answer falls through {#web-shell/FR-418/S3}
- **WHEN** the host's `tool_wording/2` answers `nil` for a `Bash` call whose input carries the description "List the files"
- **THEN** the row reads "List the files"

### Requirement: `web-shell/FR-413` — a product words the run events it records

For a run event, the shell SHALL draw the words the registered panes give
for the key `{:run_event, kind, payload}` when one gives them. Otherwise
it SHALL draw the kit's sentence for a kind the engine declares, and a
sentence formed from the kind's name for a kind a product declares. The
kit SHALL hold no sentence of its own for a product-declared kind.

#### Scenario: a pane's words win {#web-shell/FR-413/S1}
- **WHEN** a registered pane's `label/1` answers `"Planning the designs"` for `{:run_event, "phase_changed", %{"to" => "planning"}}`
- **THEN** the event's row reads "Planning the designs"

#### Scenario: a product kind with no pane answer reads by its name {#web-shell/FR-413/S2}
- **WHEN** no pane answers and the run records a `phase_changed` event that a product's pipeline declares
- **THEN** the row reads "Phase changed"

#### Scenario: an engine kind keeps a generic sentence {#web-shell/FR-413/S3}
- **WHEN** no pane answers and the run records `run_restored` with outcome `restored` and a ref
- **THEN** the row says the last version was restored and names the ref
- **AND** it does not say "preview"

### Requirement: `web-shell/FR-414` — the composer and transcript draw only the product's suggestions, examples, commands and posters

The suggestions row SHALL draw each action the product passes, with the
words and the event that action carries, and SHALL draw no action of its
own. The composer SHALL animate only the examples the product passes. The
slash command menu SHALL describe a command by the description the product
passes, or by its name alone. A template's card SHALL show the poster at
the URL the template carries, and no image when it carries none.

#### Scenario: an action carries its own words and event {#web-shell/FR-414/S1}
- **WHEN** the product passes one action with the words "Ship it" and the event `ship`, and no other action
- **THEN** the suggestions row shows one action button reading "Ship it", and pressing it sends `ship`

#### Scenario: no examples leave a still placeholder {#web-shell/FR-414/S2}
- **WHEN** the composer is drawn at the landing position with no examples
- **THEN** its placeholder reads "Ask <product name>..." and carries no animated copy

#### Scenario: a command without a description shows its name {#web-shell/FR-414/S3}
- **WHEN** the product's slash commands include `new-design` with no description
- **THEN** the menu row shows `/new-design` and no description

#### Scenario: a template without a poster draws no image {#web-shell/FR-414/S4}
- **WHEN** the conversation's template has a title and no poster URL, then a poster URL `/p/1.webp`
- **THEN** the first card shows the title and no `img`, and the second card's `img` reads `/p/1.webp`

### Requirement: `web-shell/FR-415` — the chrome titles only the platform's own sections and capabilities

The narrow-window notice SHALL list the shell's own capabilities and those
the product passes, each in the words it passes. Settings SHALL title a
platform section in the kit's words and a product section by the title the
product passes with it. `guidance` is a platform section, and `connected` is a
product section. The waiting slot SHALL say a build step only in the
words the product passes.

#### Scenario: no product capabilities lists only the shell's {#web-shell/FR-415/S1}
- **WHEN** a window narrower than every threshold is drawn and the product passes no capabilities
- **THEN** the notice lists only navigation, projects, conversations and run progress

#### Scenario: a product section keeps the title it passes {#web-shell/FR-415/S2}
- **WHEN** the product passes the sections `environments` and `connected` with the titles "Environments" and "Connected", and the platform sections `members` and `guidance`
- **THEN** the side navigation reads "Environments", "Connected", "Members" and "Guidance"

#### Scenario: a build step without words draws its progress only {#web-shell/FR-415/S3}
- **WHEN** the waiting slot draws a build step and the product passes no words for it
- **THEN** the slot draws the progress indicator with no text naming dependencies, compiling or the app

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
