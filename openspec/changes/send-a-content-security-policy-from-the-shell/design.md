## Context

Facts read on `main` (c30956dd0) and `lane/land-all` (ab300360a), identical
on both for every file named here:

- `shell_pipelines/1` defines `:browser` (`:browser_session` then
  `:browser_user`), `:require_member`, `:tenant`, `:identity_throttle` and
  `:passkey_offer` (`packages/lagrange_web_kit/lib/lagrange_web/shell/router.ex:35-78`).
  `lagrange_routes(layouts:)` adds `:lagrange_layouts` (`:146-152`). A
  product pipes them in its own orders: Axonn's front door is
  `[:browser_session, :front_door_session, :browser_user, :front_door]`.
- The only header plug is `:put_secure_browser_headers` (`router.ex:51`).
  Phoenix 1.8.14 adds `content-security-policy: base-uri 'self';
  frame-ancestors 'self';` only when the response has none
  (`deps/phoenix/lib/phoenix/controller.ex:1410-1427`).
- The root layout renders two inline scripts: the theme script, fixed text
  (`lib/lagrange_web/components/layouts/root.html.heex:15-17`), and the
  client-state boot script, read at run time from the product's build and
  cached in `:persistent_term` (`root.html.heex:18-20`,
  `lib/lagrange_web/shell/live/client_scope.ex:32-52`). It then renders the
  product's `root_extras` (`root.html.heex:34`, `web-shell/FR-409`), which
  for Axonn is an inline analytics script loading `https://mc.yandex.ru`.
- Every `<script :type={Phoenix.LiveView.ColocatedHook}>` in the kit (29)
  is extracted into the bundle at compile time and renders nothing
  (`deps/phoenix_live_view/lib/phoenix_live_view/colocated_hook.ex:179-188`,
  LiveView 1.2.12). None uses `runtime`, the one form that renders inline.
  LiveView's client uses no `eval` and sets `element.style` through the
  CSSOM, which a policy does not govern.
- The kit renders 12 `style=` attributes (`shell/ui/tooltip.ex:67`,
  `shell/canvas/agent_cursors.ex:40`, ...); Axonn 18. A policy without
  `'unsafe-inline'` in `style-src` drops each one.
- Lucide glyphs are CSS masks over `data:image/svg+xml` URLs, which
  `img-src` governs. Fonts and the bundle load from the endpoint's own
  origin; neither product sets `static_url`.
- `LagrangeWebKit.CSP.policy/1` joins directives and writes `'none'` for an
  empty one; `CSP.socket_source/1` gives the `ws(s):` origin
  (`lib/lagrange_web_kit/csp.ex`). The admin console builds its policy with
  them (`packages/lagrange_admin_kit/lib/lagrange_admin_web/content_security_policy.ex`).

## Goals / Non-Goals

Goals: every shell pipeline sends a policy that reports injected script
and stops it once the product enforces, the kit's own pages keep working
under it, and a product can add what it loads. Non-goals are in the
proposal.

## Decisions

### D1. A plug at the head of every shell pipeline, keeping a set header

`LagrangeWeb.Plugs.ContentSecurityPolicy` is the first plug of each
pipeline `shell_pipelines/1` defines and of `:lagrange_layouts`. It sets the
policy when the response has neither `content-security-policy` nor
`content-security-policy-report-only`, and does nothing otherwise, so a
route piping several shell pipelines computes the policy once, and an
endpoint's own policy (the admin console) wins. Which of the two
headers it sets is D7. Enforced, it runs before
`:put_secure_browser_headers`, so Phoenix's two-directive default is
not sent from a shell pipeline; report-only, Phoenix's default is still
sent and enforced as before this change.
The pipeline names live in one list in
`LagrangeWeb.Shell.Router`, read by the macro and by the test, so a new
pipeline cannot miss the plug.

Alternatives: a `csp:` default in `LagrangeWebKit.SecurityHeaders`.
Rejected: it would change `web-shell/FR-421/S1`, which an approved change
states, and it would put a policy on non-HTML endpoints too. Only
`:browser_session`: rejected, a product pipes the others in its own order
(Axonn's front door), and the owner asked that every pipeline send it.
`put_secure_browser_headers(%{"content-security-policy" => ...})`: rejected,
it overwrites an endpoint's policy and takes a fixed value at compile time.

### D2. The default policy

| Directive | Sources | Why |
|---|---|---|
| `default-src` | `'self'` | Anything not named below. |
| `script-src` | `'self'`, the static origin, the theme and boot script hashes | No `'unsafe-inline'`, no `'unsafe-eval'` (D3). |
| `style-src` | `'self'`, the static origin, `'unsafe-inline'` | Style attributes (D4). |
| `img-src` | `'self'`, the static origin, `data:` | Lucide masks. |
| `font-src` | `'self'`, the static origin | The preloaded Geist font. |
| `connect-src` | `'self'`, `CSP.socket_source(endpoint.url())` | The live socket; `'self'` covers it only in CSP 3. |
| `frame-src` | none; `'self'` with `code_reloader: true` | `Phoenix.LiveReloader`'s frame in dev, as the admin console does. |
| `object-src` | none | Plugins. |
| `base-uri` | `'self'` | As Phoenix sends today. |
| `frame-ancestors` | `'self'` | As Phoenix sends today. |
| `form-action` | `'self'` | A form posts only to its own origin unless the product adds a host. |

The static origin is the origin of `endpoint.static_url()` when it differs
from `endpoint.url()`; with neither product setting `static_url` it adds
nothing. Every part is fixed for a running build, so the string is the same
on every request; the plug builds it per request from cached parts, as the
admin console does, and a product's extension may vary it.

### D3. Hashes, not nonces

The theme script's text becomes one string in `LagrangeWeb.Layouts`,
rendered raw and hashed from the same string at compile time, so the hash
cannot drift from what the page sends. `ClientScope` computes the boot
script's hash when it caches the script and answers it beside the script.
Both hashes are in every policy, whether the page renders the boot script
or not. `LagrangeWebKit.CSP.hash/1` answers `'sha256-<base64>'` for a
string, for a product's own inline script (Axonn's counter).

Alternative: a per-request nonce assigned to the conn and written on each
inline script. Rejected for the default: the policy would differ on every
response, every inline script in a product's `root_extras` would have to
read an assign, and the kit's two scripts are fixed for a build. LiveDashboard
and the Swoosh mailbox expect a nonce
(`deps/phoenix_live_dashboard/lib/phoenix/live_dashboard/layouts/dash.html.heex:4`,
`deps/swoosh/lib/plug/templates/mailbox_viewer/index.html.eex:156`); they are
dev routes, and a product pipes them through a dev pipeline of its own after
`:browser` that sets their policy with `put_secure_browser_headers/2`, which
replaces the header.

### D4. `'unsafe-inline'` for styles, for now

Twelve kit attributes and eighteen Axonn ones would vanish without it, and
`style-src-attr` alone would still need the same keyword. An injected style
can restyle a page but cannot run script. Moving the attributes to classes
is its own change; this one records it as a risk.

### D5. The extension appends

`shell_pipelines(csp: {module, function, args})` is passed to the plug.
The function answers `[{directive, [source]}]` on each request; each
source is appended to the default's sources for that directive, and a
directive the default lacks is added. Appending cannot weaken the default
by accident: a product that wants `'unsafe-inline'` for scripts has to
write it. A product that needs a different policy outright sets it on its
endpoint (D1), which is also how it covers a 404 or a route with no
pipeline. The option is a router argument read at compile time, not
`Application` env, so the package surface rule holds.

Alternative: replace by directive. Rejected: a product adding one frame
origin would have to restate `'self'` and lose any default added later.

### D6. Tests read the response, not the code

One file, `test/lagrange_web/shell/content_security_policy_test.exs`:
each pipeline in the router's list, called alone on a session-initialized
conn, reports the default exactly once and enforces none of it (S1);
every `GET` route the test router mounts through a shell pipeline
reports it (S2); a rendered root layout's inline scripts hash into
`script-src` (S3); `csp:` appends (S4); an endpoint policy set before
the router is kept (S5); with `enforce_csp: true` every pipeline and
`:lagrange_layouts` enforce it instead (S6). S2 walks
`Phoenix.Router.routes/1`, so a route added later is covered with no
edit.

### D7. Report-only by default, enforced on a product's word

Decided by the owner on 2026-11-09 (SCR-002). The plug sends the default
as `content-security-policy-report-only`: nothing on a page breaks, and
the browser reports each violation in its console. A product switches
to `content-security-policy` with `shell_pipelines(enforce_csp: true)`
once its pages are clean, and the plug in a pipeline of its own takes
`enforce: true`. The switch is a router argument read at compile time,
like `csp:` (D5). The kit's toggles keep their inline `onclick`: they
are reported, not refused, until a product enforces.

`csp:` cannot carry the switch: it names a function asked per request
for sources, and enforcement is a mode of the build, not a source.

No reporting endpoint: the console is where a product looks while it
clears its pages, and a product that wants reports collected names
`report-uri` through `csp:`.

Alternatives: enforce by default and move the toggles off inline
handlers (SCR-002's recommendation), or add `'unsafe-hashes'` and the
handlers' hashes to the default. Rejected by the owner: the UI kit is
product territory, and a product's own pipeline (Axonn's designer emits
inline actions in static HTML ported to Phoenix) must not break under a
strict platform default.

## Risks

- Report-only stops nothing: an injected script still runs on a
  product's pages until the product enforces. The console shows what
  enforcement would refuse, and task 3.1's entries are what Axonn adds
  before it does.
- Browsers ignore `frame-ancestors` in a report-only policy and log
  that they do. Phoenix's enforced `frame-ancestors 'self'` still comes
  from `:browser_session`, as before this change.
- Enforced, a product page that loads from a host the product forgot to
  add breaks for the person until the product adds it. Task 3.1 runs
  both products' browser suites against this branch first.
- Chrome applies `form-action` to the redirect after a form post, so a form
  that posts to the product and is redirected to a payment provider is
  blocked unless the product adds that host. Axonn has two such
  controllers (proposal, Consumers).
- `'unsafe-inline'` in `style-src` (D4).

## Enforcement

`web-shell/FR-434` by the one test file of D6, run by `mix precommit` on
the web kit. The pipeline list is shared by the macro and the test, so a
pipeline without the plug fails S1, and S6 fails if the switch misses a
pipeline.

## Overlaps

- `specify-what-the-web-edge-promises` (approved, open): states
  `LagrangeWebKit.SecurityHeaders` as it is (`web-shell/FR-421`). This
  change leaves that module and its test file alone.
- `headless-platform-routes` (in progress): edited `shell_pipelines/1` for
  `otp_app`; its open task does not touch the macro.
- `split-the-core-from-the-agent-studio` (approved): keeps
  `Shell.Router` in the web kit (its design D2). `ClientScope` moves with
  the root layout if it moves, and the hash moves with it.
- `scan-changed-projects-with-sobelow-at-precommit` (`lane/sobelow`,
  approved): asks Reelsberry to fix or skip its CSP finding on `:site`;
  this change gives it the plug to fix it with.
- No other change on `main` or a `lane/*` branch names
  `LagrangeWebKit.SecurityHeaders`, `shell_pipelines` or a content
  security policy (searched 2026-11-06).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `LagrangeWebKit.CSP.policy/1`, `socket_source/1` | Reused to build the default. |
| `LagrangeWebKit.SecurityHeaders` | Unchanged; the endpoint-level override and escape hatch. |
| `LagrangeAdminWeb.ContentSecurityPolicy` | Pattern reused (per-request build, live-reload frame); not shared, its directives are the admin's. |
| Phoenix `put_secure_browser_headers/2` | Kept after the plug for its other headers; its CSP default is pre-empted. |
| `LagrangeWeb.Shell.Live.ClientScope` cache | Reused to hold the boot script's hash. |
| `Phoenix.Router.routes/1` | Reused by the S2 sweep. |

## Follow-up from task 3.1

Run on 2026-11-06 against each product's own Lagrange pin with this
change ported (SCR-001), in scratch worktrees. Drafts, not landed:
Axonn `lane/shell-csp-adopt` `ffcf64a9a`, Reelsberry
`lane/shell-csp-adopt` `b83b7d9`. Each lands with that product's bump
past this change. The run enforced the policy; under the report-only
default (D7) the same violations are only reported, and the entries
below are what each product adds before it enforces.

- Axonn, browser suite with no entry: 189 refused frames (the frame
  endpoint's tenant hosts), 10 refused inline handlers (the kit's
  toggles, SCR-002), 2 refused `blob:` images (upload previews).
  Its `csp:` entries:
  - `script-src`: `https://mc.yandex.ru`, `https://yastatic.net`, the
    Metrika counter's hash; `'unsafe-hashes'` and the two toggle
    handler hashes, since the kit keeps the handlers (SCR-002).
  - `img-src`: `blob:`, `https://mc.yandex.ru`.
  - `connect-src`: the origin of `Lagrange.Storage.Objects`'
    `browser_endpoint` or `endpoint`, `https://mc.yandex.ru`.
  - `frame-src`: the frame endpoint's `scheme://*.<base_domain>[:port]`,
    the gallery origin, `blob:`, `https://mc.yandex.ru`; `'self'` only
    where its probe routes are compiled in.
  With them, the run logs one refusal, from a test that evaluates a
  string inside an `about:blank` frame (`design_frame_test.exs:1040`);
  the product rewrites that step. The Metrika entries come from the
  counter's source, not a run: the counter renders only in `:prod`.
- Reelsberry: the shell's pages need nothing. Its identity forms render
  on `/` through its own `:site` pipeline and layout, which the shell
  does not reach; its draft plugs the policy into `:site` with its
  theme script's hash, and keeps `/dev` out.
- `form-action`: neither product posts a form that is redirected to
  another origin; both off-origin redirects answer a `GET`.
