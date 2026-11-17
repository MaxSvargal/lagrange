# lagrange_web_kit usage rules

The web framework a Lagrange product mounts: `use LagrangeWeb, :live_view`
and its siblings, the studio shell, sign-in, passkeys, organizations and
invitations, and the endpoint's security headers.

- Define live views, components and controllers with `use LagrangeWeb, ...`.
  Translate the product's words with the backend
  `config :lagrange_web_kit, gettext:` names; `LagrangeWeb.Gettext` holds only
  the kit's own words.
- Pass the product's panes to `LagrangeWeb.Shell`; the shell names no
  product module, and product code never patches it.
- Name the router in `config :lagrange_web_kit, router:` so the kit's `~p`
  paths verify; `LagrangeWebKit.Routes.verify!/1` checks them.
- Set `LagrangeWebKit.SecurityHeaders` and a `LagrangeWebKit.CSP` policy on
  every endpoint, and check the live socket's origin with
  `LagrangeWebKit.Origin`.
- Name what a page loads from elsewhere (an analytics host, a frame origin,
  `LagrangeWebKit.CSP.hash/1` of an inline script) in `shell_pipelines(csp:
  {module, function, args})`; it adds to the shell's default policy. Put
  `LagrangeWeb.Plugs.ContentSecurityPolicy` first in a pipeline of the
  product's own.
- The shell's policy is report-only by default. Once the console
  reports no violation, enforce it with
  `shell_pipelines(enforce_csp: true)` (the plug's `enforce: true`).
- List `LagrangeWeb.Shell.CapabilityTier` in `config :lagrange_observability,
  :telemetry_modules`; `CapabilityTier.metrics/0` puts its events on the dashboard.
- Mount `plug LagrangeWeb.Plugs.Health` in the endpoint, ahead of the router
  and the request logger, rather than writing a health check. Export links are
  routed by `lagrange_routes/1`.
- Mount `LagrangeWebKit.LiveAuth` so a revoked session ends its live view.
- Stream a download through `LagrangeWebKit.Download`; pass the object read
  as a function, never load a whole body into memory.
- Declare each studio interaction in `LagrangeWeb.Interaction` with its
  responsiveness tier.
- Record a switch's client-measured wait with
  `LagrangeWeb.Interaction.Telemetry.painted/4`, from the view's handler of
  `live_optimistic`'s `"interaction_painted"` report.

- `LagrangeWeb.Shell.Live.TranscriptPane.peek/2` draws a conversation's last turns as a string, off the LiveView's process, through the scope it is given.
- A nested LiveView gets its parent's assigns on the dead render only
  (`assign_new`); the connected mount sees only `:session`, and a page
  reached by live navigation never had one. Pass what the child rebinds in
  `:session`, as a product's `OrganizationSettingsLive.Embedded.session/1` does.
- A product's sign-in page reads `LagrangeWeb.AuthController.pending_unconfirmed_key/0`
  from the session to tell a person their address awaits confirmation, and
  offers a fresh link through `LagrangeWeb.Auth.IdentityForm.resend_confirmation/2`.
- Send a person back to the studio with
  `LagrangeWeb.Live.PasskeysLive.studio_path/1`; it keeps a `return_to` only
  when it points under `/workspace/studio`.

## Shell surfaces and text

- Every piece of text is a `LagrangeWeb.Shell.Type` step. Rank by size and
  weight first, then by colour: `text-foreground` for what is said,
  `text-muted-foreground` for who said it and when. One accent per view.
- Raise a surface (`bg-card` and a `shadow-surface-*`) rather than divide it
  from its ground with a border or a rule. A control in a group takes its edge
  from the group; a control's corner comes from its size, never the call site;
  the composer field has no border.
- Tone is an icon's colour, never a border's.
- An action is a control, never an underlined link: `<.action_button>`,
  `emphasis="filled"` when it stands alone under text, quiet in a toolbar.
  Keep underlines for links to places.
- A platform note is that pattern: a raised card, the author line
  (`:annotation`, muted, a tone icon), the sentence (`:prose`), then its
  actions in a row under it, aligned to the text's start.
