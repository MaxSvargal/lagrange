# lagrange_web_kit usage rules

The web framework a Lagrange product mounts: `use LagrangeWeb, :live_view`
and its siblings, the studio shell, sign-in, passkeys, and the endpoint's
security headers.

- Define live views, components and controllers with `use LagrangeWeb, ...`.
  Translate the product's words with the backend
  `config :lagrange_web_kit, gettext:` names; `LagrangeWeb.Gettext` holds only
  the kit's own words.
- Mount the kit's pipelines and routes with `LagrangeWeb.Router`'s
  `shell_pipelines/1` and `lagrange_routes/1`; the product draws its own
  shell, panes and words.
- Run a live view's mount through `LagrangeWeb.Hooks.on_mount/4` stages
  (`:sandbox`, `:member`, `:tenant`, `:locale`, `:identity`), listed by
  `LagrangeWeb.Hooks.hooks/1`; pass a nested view what it rebinds with
  `LagrangeWeb.Hooks.session/1`.
- Follow a run's events with `use LagrangeWeb.RunFeed` and
  `LagrangeWeb.RunFeed.follow/2`, `LagrangeWeb.RunFeed.follow/3` or
  `LagrangeWeb.RunFeed.follow_topic/3`; drop
  the subscription with `LagrangeWeb.RunFeed.unfollow/1`.
- Name the router in `config :lagrange_web_kit, router:` so the kit's `~p`
  paths verify; `LagrangeWebKit.Routes.verify!/1` checks them.
- Set `LagrangeWebKit.SecurityHeaders` and a `LagrangeWebKit.CSP` policy on
  every endpoint, and check the live socket's origin with
  `LagrangeWebKit.Origin`: `check_origin: {LagrangeWebKit.Origin, :listed?, [endpoint]}`
  (`LagrangeWebKit.Origin.listed?/2`) also accepts the tenant's listed domains.
- Name what a page loads from elsewhere (an analytics host, a frame origin,
  `LagrangeWebKit.CSP.hash/1` of an inline script) in `shell_pipelines(csp:
  {module, function, args})`; it adds to the shell's default policy. Put
  `LagrangeWeb.Plugs.ContentSecurityPolicy` first in a pipeline of the
  product's own.
- The shell's policy is report-only by default. Once the console
  reports no violation, enforce it with
  `shell_pipelines(enforce_csp: true)` (the plug's `enforce: true`).
- Mount `plug LagrangeWeb.Plugs.Health` in the endpoint, ahead of the router
  and the request logger, rather than writing a health check.
- Serve the organization picker (`/organizations`), the invitation page
  (`/invitations/:id`) and the export link (`/exports/:token`) in the
  product, behind `:require_member` for the picker. Bind a session with
  `LagrangeWeb.SessionBinding.enter/3`, answer a refusal with
  `LagrangeWeb.SessionBinding.refusal_status/1` and a refused creation with
  `LagrangeWeb.SessionBinding.creation_status/1`, and build the creation form
  with `LagrangeWeb.SessionBinding.creation_form/1`. An invitation's page
  reads `Lagrange.Accounts.Invitation.state/1`.
- Mount `LagrangeWebKit.LiveAuth` so a revoked session ends its live view.
- Stream a download through `LagrangeWebKit.Download`; pass the object read
  as a function, never load a whole body into memory.
- Declare each studio interaction in `LagrangeWeb.Interaction` with its
  responsiveness tier.
- Record a switch's client-measured wait with
  `LagrangeWeb.Interaction.Telemetry.painted/4`, from the view's handler of
  `live_optimistic`'s `"interaction_painted"` report.

- A nested LiveView gets its parent's assigns on the dead render only
  (`assign_new`); the connected mount sees only `:session`, and a page
  reached by live navigation never had one. Pass what the child rebinds in
  `:session`, as a product's `OrganizationSettingsLive.Embedded.session/1` does.
- A product's sign-in page reads `LagrangeWeb.AuthController.pending_unconfirmed_key/0`
  from the session to tell a person their address awaits confirmation, and
  offers a fresh link through `LagrangeWeb.Auth.IdentityForm.resend_confirmation/2`.
- A product's registration page passes the session's `"return_to"` to
  `LagrangeWeb.Auth.IdentityForm` as `return_to`, so a registration from an
  invitation link is judged by the inviting organization.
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
- Before changing anything a person sees, load the `ui-method` skill this
  package ships (`package_skills: [:lagrange_web_kit]`); print dates through
  `LagrangeWeb.Format.date/1` and `moment/1`.

## Experiments and flags

- Declare each experiment or flag in its own module and list it under
  `config :lagrange_web_kit, LagrangeWeb.Experiments, declarations: [...]`:
  `use LagrangeWeb.Experiments.Declaration, key: :front, variants: [a: 5000, b: 5000], control: :a, goals: [:brief]`,
  or `flag: true, rollout: 1000` for a flag (`off`/`on`, `rollout` of 10000
  on). Weights sum to 10000; the boot check refuses a bad declaration.
  Bump `version:` to reassign every browser; changing weights keeps them.
  (advisory: covered by packages/lagrange_web_kit/test/lagrange_web/experiments/declaration_test.exs)
- `LagrangeWeb.Experiments.Plug` runs from `lagrange_endpoint_plugs`. Read
  in a controller or mount with `{conn, variant} = LagrangeWeb.Experiments.variant/2`
  or `{conn, on?} = LagrangeWeb.Experiments.enabled?/2` and keep the returned conn: it
  carries the signed `_lg_xp` cookie and `cache-control: private`,
  `vary: cookie`. `LagrangeWeb.Experiments.peek/2` reads without enrolling;
  `LagrangeWeb.Experiments.assignments/1` (also
  `conn.assigns.lagrange_experiments`) lists what this request read.
  (advisory: covered by packages/lagrange_web_kit/test/lagrange_web/experiments/plug_test.exs)
- Count a declared goal with `LagrangeWeb.Experiments.goal/3`; it counts once per
  browser, never for a forced browser or a crawler. Enrolments and goals
  reach `lagrange.experiment.enrolled.count` and
  `lagrange.experiment.goal.count`, read on the admin's `/experiments/web`.
  (advisory: covered by packages/lagrange_web_kit/test/lagrange_web/experiments/counts_test.exs)
- Force a variant in a link with `?ab_front=b` or `?ff_flag=on|off`; an
  empty value (`?ab_front=`) clears it. Conclude in a deployment with
  `LAGRANGE_EXPERIMENTS="front=b,flag=on"`: every browser gets that variant
  and nothing is counted.
  (advisory: covered by packages/lagrange_web_kit/test/lagrange_web/experiments/config_test.exs)
