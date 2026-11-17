# Changelog

## Unreleased

### Breaking

- The kit's browser events are `lagrange:<name>` and its response headers `x-lagrange-<name>`; the slot health check asks `/_lagrange/serving`. `mix lagrange_web_kit.upgrade`, run by `mix lagrange.upgrade`, rewrites a product's `axonn:` kit events, `x-axonn-` kit headers and `/_axonn/serving` in its `lib`, `assets`, `dev`, `test` and `ops/caddy` sources, and leaves its own names (`web-shell/FR-416`, `web-shell/FR-417`).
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

- `LagrangeWeb.Telemetry`, with `metrics/0` and `start_link/1`, is gone: the
  product owns its telemetry module, and the kit's events are `[:lagrange, ...]`
  (`platform/FR-057`).
- `LagrangeWeb.Shell.Rail.rail_sheet_toggle/1` is `rail_sheet_toggles/1`: the
  phone menu bar's Chat and History items, taking `item_class` (`studio/FR-532`).
- `LagrangeWeb.Shell.Rail.Presenter.recent_sessions/2` and
  `session_count_label/1` are gone with the landing index (`studio/FR-550`).
