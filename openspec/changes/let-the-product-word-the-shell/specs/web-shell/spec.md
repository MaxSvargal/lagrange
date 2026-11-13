## ADDED Requirements

### Requirement: `web-shell/FR-418` — a product words its own tool calls

The transcript SHALL draw the sentence the configured transcript host's
`tool_wording/2` gives for a tool call. When the host gives `nil` or does
not implement the callback, it SHALL draw the kit's sentence for the call,
as it does today.

#### Scenario: the host's words win {#web-shell/FR-418/S1}
- **WHEN** a host's `tool_wording/2` answers `"Checked the pricing page"` for a `Read` call
- **THEN** the transcript row reads "Checked the pricing page"

#### Scenario: a nil answer falls through {#web-shell/FR-418/S3}
- **WHEN** the host's `tool_wording/2` answers `nil` for a `Bash` call whose input carries the description "List the files"
- **THEN** the row reads "List the files"

### Requirement: `web-shell/FR-413` — a product words the run events it records

For a run event, the shell SHALL draw the words the registered panes give
for the key `{:run_event, kind, payload}` when one gives them. Otherwise
it SHALL draw the kit's sentence for the kind, as it does today.

#### Scenario: a pane's words win {#web-shell/FR-413/S1}
- **WHEN** a registered pane's `label/1` answers `"Planning the designs"` for `{:run_event, "phase_changed", %{"to" => "planning"}}`
- **THEN** the event's row reads "Planning the designs"

### Requirement: `web-shell/FR-414` — the composer and transcript draw the product's suggestions, examples, commands and posters

The suggestions row SHALL draw each action the product passes, with the
words and the event that action carries; an entry that carries neither
keeps the kit's words and event for it. The composer SHALL animate the
examples the product passes, and the kit's examples when it passes none.
The slash command menu SHALL describe a command by the description the
product passes, or by the kit's description when it passes none. A
template's card SHALL show the poster at the URL the template carries,
or the kit's poster path when it carries none. A value the product passes
explicitly as empty SHALL be drawn as empty, with no default.

#### Scenario: an action carries its own words and event {#web-shell/FR-414/S1}
- **WHEN** the product passes one action with the words "Ship it" and the event `ship`, and no other action
- **THEN** the suggestions row shows one action button reading "Ship it", and pressing it sends `ship`

#### Scenario: empty examples leave a still placeholder {#web-shell/FR-414/S2}
- **WHEN** the composer is drawn at the landing position and the product passes the empty list of examples
- **THEN** its placeholder reads "Ask <product name>..." and carries no animated copy

#### Scenario: a command with an empty description shows its name {#web-shell/FR-414/S3}
- **WHEN** the product's slash commands include `new-design` with the empty description
- **THEN** the menu row shows `/new-design` and no description

#### Scenario: an empty poster draws no image {#web-shell/FR-414/S4}
- **WHEN** the conversation's template has a title and the empty poster URL, then a poster URL `/p/1.webp`
- **THEN** the first card shows the title and no `img`, and the second card's `img` reads `/p/1.webp`

### Requirement: `web-shell/FR-415` — the chrome titles the sections and capabilities the product passes

The narrow-window notice SHALL list the shell's own capabilities and those
the product passes, each in the words it passes, and the kit's current
capability rows when the product passes none. Settings SHALL title a
platform section in the kit's words and a product section by the title the
product passes with it. The waiting slot SHALL say a build step in the
words the product passes, or the kit's current words when it passes none.
A value passed explicitly as empty SHALL be drawn as empty, with no
default.

#### Scenario: empty capabilities list only the shell's {#web-shell/FR-415/S1}
- **WHEN** a window narrower than every threshold is drawn and the product passes the empty list of capabilities
- **THEN** the notice lists only navigation, projects, conversations and run progress

#### Scenario: a product section keeps the title it passes {#web-shell/FR-415/S2}
- **WHEN** the product passes the sections `environments` and `connected` with the titles "Environments" and "Connected", and the platform sections `members` and `guidance`
- **THEN** the side navigation reads "Environments", "Connected", "Members" and "Guidance"

#### Scenario: empty build words draw progress only {#web-shell/FR-415/S3}
- **WHEN** the waiting slot draws a build step and the product passes the empty build words
- **THEN** the slot draws the progress indicator with no text naming dependencies, compiling or the app
