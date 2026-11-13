## Why

`let-the-product-word-the-shell` (stage 1) adds the hooks a product uses
to word its own shell, with the kit's current Axonn words as their
defaults. Those defaults are the reason for the work: while they stay, the
kit still says "Planning the designs" and "Build the app", Reelsberry
inherits them, and every Axonn wording change is still a Lagrange change.
This change is stage 2. It removes the defaults and the Axonn parts once
Axonn supplies its own words, and renames the names the kit shares with
Axonn's JavaScript.

It is split from stage 1 because it is **BREAKING** and touches three
capabilities (`web-shell`, `engine` and `deployment`) at a different time:
it can start only after Axonn's `take-the-studio-words-from-the-kit` has
landed on the stage 1 pin.

## What Changes

- **BREAKING.** The stage 1 defaults go. A product that supplies nothing
  gets generic words and no product features.
- `Canvas.AgentPresence`, `Canvas.AgentCursors` and `Live.Activity` leave
  the kit, with their tests.
- About 80 Axonn msgids leave the kit's `.pot` files and its `ru`
  catalogue.
- The engine's closed kind list drops `:phase_changed`,
  `:page_set_bound_raised` and `:dropped_acceptance_test`.
- The kit's `axonn:*` browser events become `lagrange:*`, and its
  `x-axonn-*` response headers become `x-lagrange-*`. A new
  `mix lagrange_web_kit.upgrade` rewrites them in the product's sources,
  and `mix lagrange.upgrade` runs it on the pin bump.
- The same upgrader moves the product's Caddyfile `health_uri` and tests
  from `/_axonn/serving` to `/_lagrange/serving`, and the edge route the
  platform writes checks `/_lagrange/serving`.
- The settings section `connected` becomes a product section, titled by
  the product. `guidance` stays a platform section.
- The kit's rows in `ops/baselines/old_names.tsv` for those names fall.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: modifies `FR-413`, `FR-414`, `FR-415` and `FR-418` (the
  defaults go, and the harness sentence replaces the product sentences),
  and adds `FR-416` (the kit's own event and header names, no Axonn word)
  and `FR-417` (the upgrader).
- `engine`: modifies `FR-551` (the engine's own kinds are only those the
  platform writes).
- `deployment`: adds `FR-234` (the edge checks a slot at the platform's
  serving path).

## Impact

- `lagrange_web_kit`:
  - Defaults and fallbacks: `shell/wording.ex`, `shell/suggestions.ex`,
    `shell/composer.ex`, `shell/capability_tier.ex`,
    `shell/settings_layout.ex`, `shell/waiting/presenter.ex`,
    `shell/slash_command_menu.ex`, `shell/transcript.ex`.
  - Removed: `shell/canvas/agent_presence.ex`,
    `shell/canvas/agent_cursors.ex` and `shell/live/activity.ex`.
  - Events and headers: `shell/layout.ex`, `shell/rail.ex`,
    `shell/resize_handle.ex`, `shell/ui/dialog.ex`, `shell/ui/popover.ex`,
    `live/new_version_hook.ex`, `plugs/load_scope.ex`,
    `plugs/bind_organization.ex`, `plugs/background_answer.ex` and
    `controllers/organization_controller.ex`.
  - New: `lib/mix/tasks/lagrange_web_kit.upgrade.ex`.
  - Catalogues: `priv/gettext/*.pot` and `priv/gettext/ru`.
- `lagrange_engine`: `run_event.ex`.
- `lagrange_hosting`: `routing/caddy_client.ex`, the slot route's health
  check.
- `ops/baselines/old_names.tsv`: the kit's `x-axonn-|axonn:` rows, and
  the reason on the `mcp__axonn__` rows.
- Axonn: takes the words and the three modules in its own change, before
  this change's pin.
- Reelsberry: no hand edit. Its bump runs the upgrader, which rewrites
  `ops/caddy/Caddyfile` and
  `apps/reelsberry_web/test/reelsberry_web/serving_test.exs`. After it, it
  sees the generic words.

## Non-Goals

- Deleting the platform's reads of the old names: the `/_axonn/serving`
  answer, the release and host probes' second ask, and the
  `_axonn_known` and `_axonn_passkey` reads. They fall at the window's end
  (2026-12-31) in `port-the-products-to-the-standard-connection` task 4.6,
  which owns those rows. See design Decision 6.
- Renaming the cookies again. Each is already written under
  `_<slug>_known` and `_<slug>_passkey` (`platform/FR-083/S4`), which for
  Axonn is its own name.
- New shell features, or changes to the generic words the kit already
  says for engine-owned kinds and harness tools.
- Translating the generic words into a language the kit does not already
  ship.
- Pixel or layout tests of the components that lose their defaults.

## Assumptions

- Axonn declares its three kinds through the pipeline `records` option
  and supplies its words and the three removed modules on the stage 1
  pin, before this change's pin.
- The `x-axonn-*` headers go with the `axonn:*` events. The allowlist
  gives both one reason: a product's JavaScript contract, falling "with
  the web-kit plumbing change".

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/live/studio/transcript_host.ex`
  supplies its words on the stage 1 pin. Its listeners for the kit's events
  live in `assets/js/ui/events.js`, `studio/layout/client_state.js` and
  `panel_resize.js`; the upgrader renames them.
- Reelsberry: needs a shell that says nothing about designs, pages or
  builds when it supplies no words.

Cost: one upgrade task with two rewrite rules, one health check path.
Three modules and about 80 msgids leave the kit.
Escape hatch: a product that wants other words answers the stage 1 hooks.
Nothing in the kit has to be forked.
