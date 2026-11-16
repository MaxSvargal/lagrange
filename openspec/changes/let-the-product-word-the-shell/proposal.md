## Why

The agent shell in `lagrange_web_kit` still says Axonn's words and draws
Axonn's features: "Planning the designs", "Check that the app builds",
"Build the app", the page-preview capability, the project settings
sections, the `/gallery` poster path, the canvas cursors and the
`axonn:*` browser events. Every Axonn wording change is a Lagrange change
and a pin bump, and a second product (Reelsberry) inherits words that are
not its own. Lagrange should hold the generic shell and freeze; the
product's words and features are the moving part and belong to the
product.

## What Changes

The work is two stages. This change is stage 1, which is additive. Stage 2
is **BREAKING** and is its own draft change,
`drop-the-axonn-defaults-from-the-shell`, which depends on this one. The
split lets stage 1 land and Axonn take its words (in Axonn,
`take-the-studio-words-from-the-kit`) before anything is removed.

Stage 1 adds hooks whose defaults are today's words, so Axonn sees no
change:

- `TranscriptPane.Host` gains an optional `tool_wording/2`. It turns a
  tool call into the product's sentence, or `nil` to take the kit's.
- The kit asks `Panes.label/2` for the product's words for a run event,
  with the key `{:run_event, kind, payload}`, before it says its own.
- The product passes its own suggestion actions (words and event),
  composer examples, capabilities, settings section titles, build-step
  words, slash command descriptions and template poster URL. Each hook
  defaults to today's value.
- A pipeline can declare the run-event kinds its flow records outside a
  check.
- `designer` becomes `lane` in the transcript's turn and its tone lookup.

Stage 2 (the other draft change) removes the defaults and the Axonn parts,
renames the kit's browser events and headers behind an upgrader, and moves
the edge's health check.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds the product's wording hooks, with the kit's current
  words as their defaults.
- `engine`: adds a pipeline's own declaration of the run-event kinds it
  records outside a check.

## Impact

- `lagrange_web_kit`: `shell/wording.ex`,
  `shell/live/transcript_pane/host.ex` (and `host/bare.ex`),
  `shell/panes.ex`, `shell/suggestions.ex`, `shell/composer.ex`,
  `shell/capability_tier.ex`, `shell/settings_layout.ex`,
  `shell/waiting/presenter.ex`, `shell/slash_command_menu.ex`,
  `shell/transcript.ex` and `shell/transcript/presenter.ex`; a new
  `LagrangeWeb.Shell.Lanes`.
- `lagrange_engine`: `pipelines/read.ex` and the pipeline DSL extension.
- Axonn: takes the words and the three modules in its own change, before
  stage 2's pin. Reelsberry: no edit.

## Non-Goals

- Removing any default, module, msgid, event name or header. Stage 2 owns
  them, with the upgrader and the edge health check.
- One callback for the product wording that reaches the kit through
  `Panes.label/2` and `Host`. See design Decision 1.
- New shell features, or changes to the generic words the kit already
  says for engine-owned kinds and harness tools.
- Pixel or layout tests of the components that gain attrs.

## Assumptions

- Axonn is the only product that uses the hooks before stage 2. Reelsberry
  only mounts `Shell.Router`, so no other product needs stage 1's
  defaults.

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/live/studio/transcript_host.ex`
  implements `TranscriptPane.Host` today, and
  `apps/axonn_web/lib/axonn_web/components/studio/design_variant_reply.ex`
  answers `Panes.label/1`.
- Reelsberry: needs, after stage 2, a shell that says nothing about
  designs, pages or builds when it supplies no words. Stage 1 gives the
  hooks that make that possible.

Cost: one optional Host callback, one `Panes.label/2` key, one pipeline
`records` option, attrs on six components.
Escape hatch: a product that
wants none of the hooks supplies none and sees today's shell. Nothing in
the kit has to be forked.
