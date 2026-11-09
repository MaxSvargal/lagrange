## Why

A Sobelow triage of 2026-11-06 found that pages served through the shell's
browser pipelines carry no content security policy that limits scripts.
This covers Axonn's Studio and Reelsberry's sign-in and account pages.
Sobelow cannot see it from a product: the pipelines come from the macro
`LagrangeWeb.Shell.Router.shell_pipelines/1`, not from the product's router
source. An injected `<script>` or `<object>` on any of these pages runs
with the person's session, which is a security hole by the user rule.

Read on `main` (c30956dd0) and on `lane/land-all` (ab300360a); the lines
below are the same on both:

- `:browser_session` ends with a bare `plug :put_secure_browser_headers`
  (`packages/lagrange_web_kit/lib/lagrange_web/shell/router.ex:51`). Phoenix
  1.8.14 then sends `base-uri 'self'; frame-ancestors 'self';` and nothing
  else (`deps/phoenix/lib/phoenix/controller.ex:1413`): no `default-src`,
  `script-src` or `object-src`. The other pipelines (`:browser_user`,
  `:require_member`, `:tenant`, `:identity_throttle`, `:passkey_offer`,
  `router.ex:54-76`) and `:lagrange_layouts` (`router.ex:148-150`) set no
  header.
- `LagrangeWebKit.SecurityHeaders` sends no policy unless `csp:` is given
  (`packages/lagrange_web_kit/lib/lagrange_web_kit/security_headers.ex:14,24`).
  Axonn plugs it with no options (`apps/axonn_web/lib/axonn_web/endpoint.ex:83`);
  Reelsberry does not plug it (`apps/reelsberry_web/lib/reelsberry_web/endpoint.ex:58-59`).
- Only the admin console sends a real policy, from its own endpoint
  (`packages/lagrange_admin_kit/lib/lagrange_admin_kit/endpoint.ex:120-121`,
  `admin-console/FR-013`).

## What Changes

- **Every shell pipeline sends a default policy** (`web-shell/FR-434`).
  A new plug, `LagrangeWeb.Plugs.ContentSecurityPolicy`, is the first plug
  of every pipeline `shell_pipelines/1` defines. It sets the policy when the
  response has none yet, so an endpoint's own policy still wins.
- **Report-only by default, enforced on a product's word** (SCR-002,
  design D7). The default goes out as
  `content-security-policy-report-only`: nothing on a page breaks, and
  the browser reports what the policy would refuse.
  `shell_pipelines(enforce_csp: true)` sends it as
  `content-security-policy` once a product's pages are clean.
- **The default is static per build.** The same string for every request
  of a running build: own origin for scripts, styles, images, fonts and
  sockets, plugins refused, framing, base and form targets kept to the own
  origin (design D2).
- **Inline scripts run by hash.** The root layout's two inline scripts
  (`root.html.heex:15-17` and `:18-20`) are allowed by their SHA-256 hash.
  `script-src` holds neither `'unsafe-inline'` nor `'unsafe-eval'`.
  `LagrangeWebKit.CSP.hash/1` gives a product the same for its own inline
  script.
- **A product extends it.** `shell_pipelines(csp: {module, function, args})`
  names a function asked on each request that answers further sources per
  directive. A product that needs a different policy outright sets it on its
  endpoint with `LagrangeWebKit.SecurityHeaders`, as the admin console does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: every shell pipeline sends a content security policy
  (`web-shell/FR-434`).

## Impact

- `lagrange_web_kit`, the only app the proposed contract names:
  `LagrangeWeb.Shell.Router` (`shell_pipelines/1` takes `csp:` and
  `enforce_csp:`, every
  pipeline gets the plug), the new `LagrangeWeb.Plugs.ContentSecurityPolicy`,
  `LagrangeWebKit.CSP` (`hash/1`), `LagrangeWeb.Layouts` (the theme script
  from one string), `LagrangeWeb.Shell.Live.ClientScope` (the boot script's
  hash cached with the script), its `CHANGELOG.md`, `usage-rules.md`,
  `README.md` and `api.snapshot`. Its tests gain
  `test/lagrange_web/shell/content_security_policy_test.exs`.
- `lagrange_admin_kit`: none. Its endpoint sets its policy ahead of the
  router, which the plug keeps (`web-shell/FR-434/S5`).
- No resource, migration or `Application` env change.

## Non-Goals

- A product's own pipelines, such as Reelsberry's `:site`
  (`apps/reelsberry_web/lib/reelsberry_web/router.ex:9-16`). The plug is
  public so a product can put it there; Lagrange does not edit a product.
- Responses that reach no pipeline: a 404 for an unmatched path, the
  inbound webhook (`router.ex:136-138`), a product route with no pipeline.
  These are the endpoint's, through `LagrangeWebKit.SecurityHeaders`.
- Changing `LagrangeWebKit.SecurityHeaders`. With no `csp:` it still sends
  none, as `web-shell/FR-421/S1` states.
- Nonces and a reporting endpoint (design D3, D7).
- Moving the kit's toggles off inline `onclick` (SCR-002).
- Dropping `'unsafe-inline'` from `style-src` (design D4).
- The admin console's policy (`admin-console/FR-013`).

## Assumptions

- `frame-ancestors 'self'` stays, as Phoenix sends it today; no product
  frames a shell page from another origin.
- Inline style attributes stay allowed: the kit renders 12 of them and
  Axonn 18 (counted 2026-11-06).
- Dev-only library pages a product mounts through `:browser`
  (LiveDashboard, the Swoosh mailbox) expect a nonce. The product gives
  them a dev pipeline of its own that sets their policy (design D3).

## Consumers

- Axonn: Studio, sign-in and settings take the default through its pin.
  Before it enforces, it names `csp:` in its `shell_pipelines` call for
  what the default does not cover: the Metrika counter's inline script
  and `https://mc.yandex.ru` (`apps/axonn_web/lib/axonn_web/metrika.ex:10,17`),
  the Studio's frame and gallery origins, the upload storage host
  (`live/studio/assets_pane.ex:55`), and the payment and gallery hosts a
  form posts to before an off-origin redirect
  (`controllers/billing_pay_controller.ex:20`,
  `controllers/open_design_controller.ex:26`). Task 3.1 lists the entries.
- Reelsberry: its sign-in and account pages take the default with no
  change. It may put the plug in `:site`; Sobelow still reports `:site`'s
  bare `put_secure_browser_headers`, so `scan-changed-projects-with-sobelow-at-precommit`'s
  Reelsberry step skips that row with this change as the reason.
- RESHER: does not call `shell_pipelines` on `develop` today.

Cost: one plug, two router options, one public function, one test file.
Escape hatch: an endpoint-level policy through
`LagrangeWebKit.SecurityHeaders`, which the plug keeps.
