# Changelog

## Unreleased

- `LagrangeWeb.Experiments` splits visitors between declared variants and flips flags (`web-shell/FR-1950`–`FR-1954`): declarations with `use LagrangeWeb.Experiments.Declaration`, `variant/2`, `enabled?/2`, `peek/2`, `goal/3` and `assignments/1`, a sticky signed `_lg_xp` cookie, `ab_<key>`/`ff_<key>` query forcing and `LAGRANGE_EXPERIMENTS` conclusions. The plug joins `endpoint_plugs/0`.
- `RunFeed.follow_topic/3` joins a topic for the scope's tenant; a topic that does not name it joins nothing, logs a warning and holds nothing (`engine/FR-618`).

- The package ships the `ui-method` skill (`platform/FR-276`): the order of work, rank to treatment, space, colour, shape, actions, states, access and the kit-first ladder, in roles. A product syncs it with `package_skills: [:lagrange_web_kit]` under `usage_rules: [skills:]` and `mix usage_rules.sync --yes`.
- The kit keeps only shared utilities (`web-shell/FR-444`). Its studio components, panes, viewers, `Shell.UI` set beyond the field primitives, the pane registry, `Shell.Wording`, `Shell.Vocabulary`, `Shell.Plan`, `Shell.CapabilityTier`, `Shell.Layout` and the `studio` and `vocabulary` Gettext domains are gone; the product draws and words its own screens. `LagrangeWeb.html_helpers/0` no longer imports `Shell.UI` or the shell's `CoreComponents`. The `web_kit_draws_nothing` source rule keeps new markup and Gettext lookups out of the kit.
- `LagrangeWeb.Shell.Router`, `LagrangeWeb.Shell.Hooks` and `LagrangeWeb.Shell.Live.RunFeed` are `LagrangeWeb.Router`, `LagrangeWeb.Hooks` and `LagrangeWeb.RunFeed` (`web-shell/FR-445`). `mix lagrange_kernel.upgrade` rewrites a product's references.
### Breaking

- `LagrangeWeb.OrganizationController`, `LagrangeWeb.InvitationController`, `LagrangeWeb.ExportController`, their HTML modules and templates, and the `:organizations` and `:invitations` route groups are removed (`web-shell/FR-410`), with `index/2`, `bind/2`, `create/2`, `show/2`, `accept/2`, `create_organization_form/1`, `creation_error_message/1` and `refusal_message/1`; `mix lagrange_web_kit.upgrade` names each reference. `lagrange_routes/1` mounts sign-in and the webhook only, and `except:` takes `:auth` alone. The product serves `/organizations`, `/invitations/:id` and `/exports/:token` in its own look and words, on `LagrangeWeb.SessionBinding` (`enter/3`, `refusal_status/1`, `creation_status/1`, `creation_form/1`, `web-shell/FR-446`), `Lagrange.Accounts.Invitation.state/1` and `Lagrange.Tenancy.download_export/2`. The kit's plugs still redirect an unbound member to `/organizations`.

- The kit's browser events are `lagrange:<name>` and its response headers `x-lagrange-<name>`; the slot health check asks `/_lagrange/serving`. `mix lagrange_web_kit.upgrade`, run by `mix lagrange.upgrade`, rewrites a product's `axonn:` kit events, `x-axonn-` kit headers and `/_axonn/serving` in its `lib`, `assets`, `dev`, `test` and `ops/caddy` sources, and leaves its own names (`web-shell/FR-416`, `web-shell/FR-417`). Bump only while the product's live release answers `/_lagrange/serving`, as every pin since 2026-11-02 does; an older release would be marked down by the edge.
- `LagrangeWeb.Shell.Live.Activity` is gone, after `Canvas.AgentPresence` and `Canvas.AgentCursors`: the kit holds no Axonn canvas module. A product that read a run's activity keeps its own copy.
- `LagrangeWeb.OrganizationController.join/2`, `LagrangeWeb.OrganizationHTML.join_offers/1` and the `POST /organizations/:tenant_id/join` route are removed with email-domain joining. The organizations pages offer creating one and the invitations.

- Run as its own project from a product's `deps/lagrange`, as a product's `mix gettext.extract` alias runs it, the kit builds under `_build/lagrange_web_kit` beside the product's `deps` instead of a `_build` inside them (`platform/FR-107`). A `_build` left inside the kit by an older pin is no longer read, and can be deleted.
- The sign-in page's banner reads the declared name at run time through `LagrangeWeb.AuthBrand`, since `use AshAuthentication.Phoenix.Overrides` fixes a value at compile time (`platform/FR-103`).
- `LagrangeWeb.Plugs.Health` answers `GET /health` and names the failing part;
  `LagrangeWeb.ExportController` serves an export link, and `lagrange_routes/1`
  mounts it at `GET /exports/:token` (`platform/FR-094`). A product deletes its
  own route and controller.
- `LagrangeWeb.Shell.CapabilityTier.metrics/0` lists the tier's metrics.
- `/_lagrange/serving` answers beside `/_axonn/serving`, and the known-browser cookie takes the product's slug and reads the old name (`deployment/FR-121`, `platform/FR-083`).
- `LagrangeWeb.Shell.Router.lagrange_routes/1` mounts the inbound webhook,
  sign-in, organization and invitation routes and each registered
  extension's `routes/0` with one call (`web-shell/FR-410`).
- `lagrange_routes/1` takes `layouts:`, `auth_overrides:` and `except:`, and
  `shell_pipelines()` derives `otp_app` (`web-shell/FR-411`). With `layouts:`,
  `/sign-in`, `/register` and `/reset` are pages, and everything that sends a
  person to sign in goes there.
- A guide panel follows its region while an ancestor moves it by a transition
  or an animation, and decides its sheet from layout widths, so a sliding
  column neither leaves it behind nor floats it.
- A tracked transcript draws its rows by function rather than by a
  `TranscriptRow` component each, and sends a turn only the rows that
  changed, so the view no longer holds a copy of every row it drew.
- `Chat.chat/1` takes `transcript_reading?`, and the transcript is drawn
  `aria-busy` while its conversation is still being read, so a product's
  copy of the old transcript can stay up until the turns land.
- Every pipeline `shell_pipelines/1` defines reports a content security
  policy through `LagrangeWeb.Plugs.ContentSecurityPolicy`, unless the
  endpoint set one ahead of the router (`web-shell/FR-434`). It goes out
  as `content-security-policy-report-only`: no page breaks, and the
  browser's console names each source the policy would refuse.
  Scripts load from the endpoint's own and static origins and by the
  hash of the root layout's inline scripts; nothing else inline runs. A
  product adds what its pages load in
  `shell_pipelines(csp: {module, function, args})`, whose function
  answers `[{directive, sources}]` on each request; the sources are
  added to the default's. `LagrangeWebKit.CSP.hash/1` gives an
  inline script's source, and the script must render as exactly that text
  (`phx-no-format`, or one string rendered raw). Axonn's Metrika counter,
  for example:

  ```elixir
  def script_sources,
    do: ["https://mc.yandex.ru", "https://yastatic.net", LagrangeWebKit.CSP.hash(@counter)]
  ```

  Once its console stays clean, the product names
  `shell_pipelines(enforce_csp: true)` (or the plug's `enforce: true` in
  a pipeline of its own), and the policy is sent as
  `content-security-policy` and refuses what it reported. What each
  product adds before it enforces, found by running its browser suite
  against this change:

  - Axonn: `script-src` the counter (above); `img-src` `blob:` (upload
    previews) and `https://mc.yandex.ru`; `connect-src` the origin of
    `Lagrange.Storage.Objects`' `browser_endpoint` (or `endpoint`), where
    uploads go, and `https://mc.yandex.ru`; `frame-src` the frame
    endpoint's `scheme://*.<base_domain>[:port]`, the gallery's origin,
    `blob:` and `https://mc.yandex.ru` (and `'self'` where its probe
    routes are compiled in). The kit's toggles keep their inline
    `onclick`, so also `'unsafe-hashes'` and the hashes of the two
    handler texts in `script-src`.
  - Reelsberry: nothing for the shell's pages. Its own `:site` layout
    takes the policy only if the product plugs it there, and then needs
    its theme script's hash.
  - A form that posts to the product and is redirected to another
    origin needs that origin in `form-action`. Neither product has one:
    their off-origin redirects answer a `GET`.

### Breaking

- `LagrangeWeb.OrganizationController`, `LagrangeWeb.InvitationController`, `LagrangeWeb.ExportController`, their HTML modules and templates, and the `:organizations` and `:invitations` route groups are removed (`web-shell/FR-410`). `lagrange_routes/1` mounts sign-in and the webhook only, and `except:` takes `:auth` alone. The product serves `/organizations`, `/invitations/:id` and `/exports/:token` in its own look and words, on `LagrangeWeb.SessionBinding` (`enter/3`, `refusal_status/1`, `creation_status/1`, `creation_form/1`, `web-shell/FR-446`), `Lagrange.Accounts.Invitation.state/1` and `Lagrange.Tenancy.download_export/2`. The kit's plugs still redirect an unbound member to `/organizations`.

- The studio shell's modules moved into the product (`web-shell/FR-444`);
  `mix lagrange_kernel.upgrade` names each reference a product keeps. Gone:
  `LagrangeWeb.Shell.BudgetGate` (`render/1`);
  `LagrangeWeb.Shell.Canvas` (`canvas/1`);
  `LagrangeWeb.Shell.Canvas.AgentCursors` (`agent_cursors/1`);
  `LagrangeWeb.Shell.CapabilityTier` (`available?/2`, `capabilities/0`, `capability_tier/1`, `editing_threshold_px/0`, `events/0`, `for_width/1`, `metrics/0`, `tier_statement/1`, `unavailable/1`, `viewport_reporter/1`);
  `LagrangeWeb.Shell.Chat` (`chat/1`, `frame/1`);
  `LagrangeWeb.Shell.Composer` (`composer/1`);
  `LagrangeWeb.Shell.Gate` (`gate/1`, `registered/1`);
  `LagrangeWeb.Shell.Guide` (`host/1`, `id/1`, `panel/1`);
  `LagrangeWeb.Shell.Header` (`header/1`);
  `LagrangeWeb.Shell.LandingArrangement` (`landing_arrangement/1`);
  `LagrangeWeb.Shell.Layout` (`layout/1`);
  `LagrangeWeb.Shell.Live` (`panes/0`);
  `LagrangeWeb.Shell.Live.CapabilityTier` (`assign_tier/2`, `on_mount/4`);
  `LagrangeWeb.Shell.Live.ErrorPane` (`bucket/0`, `flush/1`, `handle_event/3`, `handle_info/2`, `init/2`);
  `LagrangeWeb.Shell.Live.RailPane` (`init/1`);
  `LagrangeWeb.Shell.Live.TranscriptPane` (`attach/2`, `directives/1`, `feed/2`, `handle_event/3`, `handle_info/2`, `init/1`, `note/3`, `note/4`, `peek/2`, `prompt/2`, `recorded_file/2`, `retrack/1`, `revisions/1`, `revisions/2`, `sending/2`, `settle_actions/1`, `settled/1`, `track/2`);
  `LagrangeWeb.Shell.Live.TranscriptPane.Host` (`addressee_of/1`, `answer/1`, `answered_here/1`, `configured/0`, `design_names/1`, `directives/3`, `encode/1`, `follow/3`, `held_assets/2`, `label/2`, `revisions/2`, `send_anyway/1`, `template/3`, `tracked/1`);
  `LagrangeWeb.Shell.Pane` (`draw/2`, `label/1`, `missing/2`, `notice/1`, `render/1`);
  `LagrangeWeb.Shell.Panes` (`artifact/2`, `ask/2`, `label/2`, `new!/1`, `notice/2`);
  `LagrangeWeb.Shell.Plan` (`checklist/1`, `fold/2`, `new/0`, `plan_pin/1`, `read/1`, `readable_keys/0`);
  `LagrangeWeb.Shell.ProjectArrangement` (`project_arrangement/1`);
  `LagrangeWeb.Shell.Rail` (`rail/1`, `rail_collapse_trigger/1`, `rail_expand_trigger/1`, `rail_overlay_trigger/1`, `sessions_nav/1`);
  `LagrangeWeb.Shell.Rail.Presenter` (`fork_source/2`, `new_session_draft/2`, `ordered_projects/1`, `ordered_sessions/1`, `project_label/2`, `session_label/1`, `untitled/0`);
  `LagrangeWeb.Shell.ResizeHandle` (`resize_handle/1`);
  `LagrangeWeb.Shell.Settings.Members` (`member_identity/1`, `members/1`, `removal_confirmation/2`, `remove_label/2`);
  `LagrangeWeb.Shell.Settings.Notifications` (`notifications/1`);
  `LagrangeWeb.Shell.SettingsCard` (`control_id/2`, `notification_control/2`, `partly_built_statement/2`, `resolve_controls/2`, `settings_card/1`, `settings_control/1`, `settings_row/1`, `settings_section/1`, `statement_for/1`, `unbuilt_control?/1`);
  `LagrangeWeb.Shell.SettingsLayout` (`section_title/1`, `settings_layout/1`);
  `LagrangeWeb.Shell.State` (`determinate/1`, `determinate/2`, `failure/1`, `state_compact/1`, `state_dot/1`, `state_indicator/1`, `states/0`, `surfaces/0`, `unavailable/1`, `view/2`, `words/1`);
  `LagrangeWeb.Shell.Suggestions` (`label/1`, `suggestions/1`);
  `LagrangeWeb.Shell.Tiers` (`at/2`, `checked_widths/0`, `min_width/1`, `region_column/0`);
  `LagrangeWeb.Shell.Transcript.Presenter` (`changed_rows/1`, `ended?/1`, `ended?/2`, `fold/1`, `fold/2`, `fold/3`, `fold/4`, `fold/5`, `fold/6`, `fold/7`, `fold/8`, `fold_tail/2`, `folded/1`, `header/1`, `held/1`, `held_refolded/1`, `redrawn_turn/2`, `refolded_at/1`, `refolded_from/1`, `turn_count/1`, `turn_rows/1`, `turn_rows/2`, `waiting_lines/1`, `waiting_lines/2`);
  `LagrangeWeb.Shell.Type` (`at/1`);
  `LagrangeWeb.Shell.Vocabulary` (`label/2`, `phrase/1`);
  `LagrangeWeb.Shell.Waiting` (`label/0`, `waiting/1`);
  `LagrangeWeb.Shell.Wording` (`cause_sentence/1`, `display_path/1`, `display_path/2`, `humanise/1`, `narration?/1`, `narration_text/1`, `narration_tool/0`, `project_path/1`, `project_path/2`, `relative/2`, `run_sentence/2`, `run_sentence/3`, `subject/1`, `tool_command/2`, `tool_command/3`, `tool_file/2`, `tool_group_sentence/1`, `tool_sentence/2`, `tool_subject/2`, `unbranded/1`);
  `LagrangeWeb.Shell.WorkspaceViews` (`workspace_views/1`);
  the `[:lagrange, :web, :capability_tier, :changed]`, `[:lagrange, :web, :capability_tier, :established]` events.
- `LagrangeWeb.Shell.Router`, `LagrangeWeb.Shell.Hooks` and `LagrangeWeb.Shell.Live.RunFeed`
  are `LagrangeWeb.Router`, `LagrangeWeb.Hooks` and `LagrangeWeb.RunFeed` (`web-shell/FR-445`): `follow/2`, `follow/3`, `follow_topic/3`, `handle_feed/2`, `hooks/1`, `on_mount/4`, `session/1`, `unfollow/1`.
- `LagrangeWeb.Shell.Canvas.AgentCursors` (`agent_cursors/1`) and `LagrangeWeb.Shell.Canvas.AgentPresence` are gone; they were Axonn's studio canvas cursors and live there as `AxonnWeb.Studio.AgentCursors` and `AxonnWeb.Studio.AgentPresence`. `mix lagrange.upgrade` names each call left in a product (`mix lagrange_web_kit.upgrade`). A transcript turn keeps its lane's tone, from the shell's six tones paired with `lanes` in order.

- `lagrange_web_kit/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `TranscriptPane.track/2` reads the conversation off the view's process
  on a connected socket. The run, `@feed` and the conversation's rows are
  assigned when the read lands, and the host's new optional
  `c:Host.tracked/1` is called then. A product that derives state from
  them right after `track/2` does that again in `tracked/1`. A newer
  `track/2` or a `retrack/1` supersedes a read in flight.
- `TranscriptPane.retrack/1` reads the same way. The new run, `@feed` and
  the rows are assigned when its read lands, and `c:Host.tracked/1` is
  called then.
- The phone menu bar is gone, with `Layout.layout/1`'s `:menu` slot and
  `LagrangeWeb.Shell.Rail.rail_sheet_toggles/1`: the chat and the menu are
  reached by swipe, and Settings by the account menu (`studio/FR-532`).
- The shell's auth controller and router read `config :lagrange_kernel`;
  `Lagrange.Platform`'s `pubsub:` and `product_name:` are read there first
  and under `:lagrange_platform` for one more pin.

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeWeb.Interaction.Telemetry.decline_reasons/0`,
  `LagrangeWeb.Interaction.Telemetry.prefix/0`,
  `LagrangeWeb.Shell.Canvas.AgentPresence.slots/1`,
  `LagrangeWeb.Shell.CapabilityTier.minimum_supported_px/0`,
  `LagrangeWeb.Shell.CoreComponents.translate_errors/2`,
  `LagrangeWeb.Shell.Declarations.refusals/0`,
  `LagrangeWeb.Shell.Guide.title_id/1`,
  `LagrangeWeb.Shell.Live.ErrorPane.bucket_window_ms/0`,
  `LagrangeWeb.Shell.Rhythm.contexts/0`, `LagrangeWeb.Shell.Rhythm.gap_steps/0`,
  `LagrangeWeb.Shell.Tiers.declared/0`, `LagrangeWeb.Shell.Tiers.tiers/0`,
  `LagrangeWeb.Shell.Transcript.Presenter.refolded/1`,
  `LagrangeWeb.Shell.Type.sizes/0`, `LagrangeWeb.Shell.Type.steps/0`,
  `LagrangeWeb.Shell.UI.Avatar.avatar/1`,
  `LagrangeWeb.Shell.UI.Avatar.avatar_fallback/1`,
  `LagrangeWeb.Shell.UI.Avatar.avatar_image/1`,
  `LagrangeWeb.Shell.UI.Card.card_footer/1`,
  `LagrangeWeb.Shell.UI.DropdownMenu.dropdown_menu_shortcut/1`,
  `LagrangeWeb.Shell.UI.Form.form_description/1`,
  `LagrangeWeb.Shell.WordSpans.class/0`, `LagrangeWeb.Shell.WordSpans.part/0`
  and `LagrangeWeb.TenantSession.key/0`.

- `LagrangeWeb.WebhookController.receive/2` is `@doc false`: products reach it
  through `LagrangeWeb.Shell.Router.lagrange_routes/1`.

## 0.1.0

### Breaking

- `LagrangeWeb.OrganizationController`, `LagrangeWeb.InvitationController`, `LagrangeWeb.ExportController`, their HTML modules and templates, and the `:organizations` and `:invitations` route groups are removed (`web-shell/FR-410`). `lagrange_routes/1` mounts sign-in and the webhook only, and `except:` takes `:auth` alone. The product serves `/organizations`, `/invitations/:id` and `/exports/:token` in its own look and words, on `LagrangeWeb.SessionBinding` (`enter/3`, `refusal_status/1`, `creation_status/1`, `creation_form/1`, `web-shell/FR-446`), `Lagrange.Accounts.Invitation.state/1` and `Lagrange.Tenancy.download_export/2`. The kit's plugs still redirect an unbound member to `/organizations`.

- `LagrangeWeb.Telemetry`, with `metrics/0` and `start_link/1`, is gone: the
  product owns its telemetry module, and the kit's events are `[:lagrange, ...]`
  (`platform/FR-057`).
- `LagrangeWeb.Shell.Rail.rail_sheet_toggle/1` is `rail_sheet_toggles/1`: the
  phone menu bar's Chat and History items, taking `item_class` (`studio/FR-532`).
- `LagrangeWeb.Shell.Rail.Presenter.recent_sessions/2` and
  `session_count_label/1` are gone with the landing index (`studio/FR-550`).
