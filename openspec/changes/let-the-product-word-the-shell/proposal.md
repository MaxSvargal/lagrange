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

Three stages. Stage 1 adds hooks whose defaults are today's words, so
Axonn sees no change. Axonn then supplies its own words through them
(`take-the-studio-words-from-the-kit` in Axonn). Stage 2 removes the
defaults and the Axonn parts from the kit.

- Stage 1, additive:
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
  - `designer` becomes `lane` in the transcript's turn and its tone
    lookup.
- Stage 2, **BREAKING**, bridged by an upgrader:
  - The stage 1 defaults go. A product that supplies nothing gets generic
    words and no product features.
  - `Canvas.AgentPresence`, `Canvas.AgentCursors` and `Live.Activity`
    leave the kit, with their tests.
  - About 80 Axonn msgids leave the kit's `.pot` files and its `ru`
    catalogue.
  - The engine's closed kind list drops `:phase_changed`,
    `:page_set_bound_raised` and `:dropped_acceptance_test`.
  - The kit's `axonn:*` browser events become `lagrange:*`, and its
    `x-axonn-*` response headers become `x-lagrange-*`. A new
    `mix lagrange_web_kit.upgrade` rewrites them in the product's sources,
    and `mix lagrange.upgrade` runs it on the pin bump.
  - The same upgrader moves the product's Caddyfile `health_uri` and
    tests from `/_axonn/serving` to `/_lagrange/serving`, and the edge
    route the platform writes checks `/_lagrange/serving`.
  - The settings section `connected` becomes a product section, titled
    by the product. `guidance` stays a platform section.
  - The kit's rows in `ops/baselines/old_names.tsv` for those names
    fall.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds the product's wording hooks, the generic words a
  product without them gets, the kit's own event and header names, and the
  upgrader that moves a product onto them.
- `engine`: adds a pipeline's own declaration of the run-event kinds it
  records outside a check.
- `deployment`: adds that the edge checks a slot at the platform's
  serving path.

## Impact

- `lagrange_web_kit`:
  - Wording and hooks: `shell/wording.ex`,
    `shell/live/transcript_pane/host.ex` (and `host/bare.ex`),
    `shell/panes.ex`, `shell/suggestions.ex`, `shell/composer.ex`,
    `shell/capability_tier.ex`, `shell/settings_layout.ex`,
    `shell/waiting/presenter.ex`, `shell/slash_command_menu.ex`,
    `shell/transcript.ex` and `shell/transcript/presenter.ex`.
  - Removed: `shell/canvas/agent_presence.ex`,
    `shell/canvas/agent_cursors.ex` and `shell/live/activity.ex`.
  - Events and headers: `shell/layout.ex`, `shell/rail.ex`,
    `shell/resize_handle.ex`, `shell/ui/dialog.ex`, `shell/ui/popover.ex`,
    `live/new_version_hook.ex`, `plugs/load_scope.ex`,
    `plugs/bind_organization.ex`, `plugs/background_answer.ex` and
    `controllers/organization_controller.ex`.
  - New: `lib/mix/tasks/lagrange_web_kit.upgrade.ex`.
  - Catalogues: `priv/gettext/*.pot` and `priv/gettext/ru`.
- `lagrange_engine`: `run_event.ex`, `pipelines/read.ex` and the pipeline
  DSL extension.
- `lagrange_hosting`: `routing/caddy_client.ex`, the slot route's health
  check.
- `ops/baselines/old_names.tsv`: the kit's `x-axonn-|axonn:` rows, and
  the reason on the `mcp__axonn__` rows.
- Axonn: takes the words and the three modules in its own change, before
  stage 2's pin.
- Reelsberry: no hand edit. Its stage 2 bump runs the upgrader, which
  rewrites `ops/caddy/Caddyfile` and
  `apps/reelsberry_web/test/reelsberry_web/serving_test.exs`. After stage
  2 it sees the generic words.

## Non-Goals

- Deleting the platform's reads of the old names: the `/_axonn/serving`
  answer, the release and host probes' second ask, and the
  `_axonn_known` and `_axonn_passkey` reads. They fall at the window's end
  (2026-12-31) in `port-the-products-to-the-standard-connection` task 4.6,
  which owns those rows. See design Decision 9.
- Renaming the cookies again. Each is already written under
  `_<slug>_known` and `_<slug>_passkey` (`platform/FR-083/S4`), which for
  Axonn is its own name.
- One callback for the product wording that reaches the kit through
  `Panes.label/2` and `Host`. See design Decision 1.
- New shell features, or changes to the generic words the kit already
  says for engine-owned kinds and harness tools.
- Translating the generic words into a language the kit does not already
  ship.
- Pixel or layout tests of the components that lose their defaults.

## Assumptions

- Axonn is the only product that uses the hooks before stage 2. Reelsberry
  only mounts `Shell.Router`, so no other product needs stage 1's
  defaults.
- The `x-axonn-*` headers go with the `axonn:*` events. The allowlist
  gives both one reason: a product's JavaScript contract, falling "with
  the web-kit plumbing change".

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/live/studio/transcript_host.ex`
  implements `TranscriptPane.Host` today, and
  `apps/axonn_web/lib/axonn_web/components/studio/design_variant_reply.ex`
  answers `Panes.label/1`.
- Reelsberry: needs a shell that says nothing about designs, pages or
  builds when it supplies no words.

Cost: one optional Host callback, one `Panes.label/2` key, one pipeline
`records` option, attrs on six components, one upgrade task with two
rewrite rules, one health check path. Three
modules and about 80 msgids leave the kit.
Escape hatch: a product that wants none of the hooks supplies none and
gets the generic shell. A product that wants other words answers the
hook. Nothing in the kit has to be forked.
