# web-shell Specification

## Purpose
The screens and components the shell draws for every product, and the rules that keep shell source free of any product.

## Requirements

### Requirement: `web-shell/FR-410` — one router call mounts the extensions' routes

A product's router SHALL be able to mount every registered extension's
routes with one call, each at the path its extension declares. A declared
inbound webhook source with no mounted route SHALL stop the boot, naming the
source. The call SHALL mount no organization, invitation or export page;
those are the product's.

#### Scenario: the platform routes mount {#web-shell/FR-410/S1}
- **WHEN** a product router calls the mount once
- **THEN** sign-in and inbound webhook routes answer at their declared paths, and `/organizations`, `/invitations/:id` and `/exports/:token` are not mounted

#### Scenario: an unrouted inbound source stops the boot {#web-shell/FR-410/S2}
- **WHEN** a product declares an inbound `telegram` source and its router mounts no extension routes
- **THEN** the boot stops naming `telegram`

### Requirement: `web-shell/FR-444` — the web kit draws and words nothing

No module under `packages/lagrange_web_kit/lib` SHALL render markup (a `~H`
sigil or a `.heex` template) or look up a user-facing string through
Gettext, except a file on the rule's allowlist, and each allowlist row
SHALL name the change that empties it or, for a screen every product
serves, say why the platform keeps it. The `source_rules` step SHALL report
each other match with its file and line.

#### Scenario: a component added to the kit fails the gate {#web-shell/FR-444/S1}

- **WHEN** a module under `packages/lagrange_web_kit/lib` renders `~H` and is not on the allowlist
- **THEN** the `source_rules` step fails naming that file and line

#### Scenario: a translated string added to the kit fails the gate {#web-shell/FR-444/S2}

- **WHEN** a module under `packages/lagrange_web_kit/lib` calls `gettext/1` or `dgettext/2` and is not on the allowlist
- **THEN** the `source_rules` step fails naming that file and line

#### Scenario: the kit is clean {#web-shell/FR-444/S3}

- **WHEN** the rule reads every file under `packages/lagrange_web_kit/lib`
- **THEN** it reports only files on the allowlist, and each row names its change or why the platform keeps it

### Requirement: `web-shell/FR-445` — the kit's utilities are named by their job, and the upgrade renames them

The kit's utilities SHALL be named by what they do, with no `Shell` segment
in a module name. `mix lagrange.upgrade` SHALL rewrite a product's
references to the old names, and running it twice SHALL change nothing the
second time.

#### Scenario: the upgrade renames a product's references {#web-shell/FR-445/S1}

- **GIVEN** a product whose router calls `LagrangeWeb.Shell.Router` and whose LiveView uses `LagrangeWeb.Shell.Live.RunFeed`
- **WHEN** the upgrade runs
- **THEN** they read `LagrangeWeb.Router` and `LagrangeWeb.RunFeed`, and the product compiles

#### Scenario: the upgrade is idempotent {#web-shell/FR-445/S2}

- **WHEN** the upgrade runs a second time over the same product
- **THEN** it changes no file

### Requirement: `web-shell/FR-424` - a signed-in person changes their password in place

The web kit SHALL offer a signed-in person a page that changes their password with the current and a new password, keeping the person's current session and ending their other sessions. When the product's authority answers `:change_password` for an organization, the refusal SHALL send the person to that page, and after the new password is set the binding SHALL complete without a new sign-in. The page SHALL link the reset flow for a forgotten password.

#### Scenario: the authority asks for a new password {#web-shell/FR-424/S1}
- **GIVEN** an authority that answers `:change_password` for member M of organization O
- **WHEN** M opens a page of O
- **THEN** M is sent to the password page, and after setting a password the rules accept, lands on the page of O asked for, bound to O

#### Scenario: a password the rules refuse {#web-shell/FR-424/S2}
- **GIVEN** the password page and organization rules that refuse the new password
- **WHEN** M submits it
- **THEN** the page shows the rule's message, the password is unchanged, and M stays signed in

### Requirement: `web-shell/FR-411` — a product chooses how the platform's routes render

The platform's route call SHALL accept the product's layouts, its auth overrides and a list of route groups to leave out. Without options, it SHALL mount what it mounts today.

#### Scenario: a product's layout {#web-shell/FR-411/S1}
- **WHEN** a product passes its own layouts and requests the sign-in page
- **THEN** the page renders inside that layout, and it still signs a user in

#### Scenario: a group left out {#web-shell/FR-411/S2}
- **WHEN** a product leaves out `:auth`
- **THEN** that route answers not found, and the rest still answer

#### Scenario: no options {#web-shell/FR-411/S3}
- **WHEN** a product calls with only its product
- **THEN** the route table equals today's

### Requirement: `web-shell/FR-431` — the web kit, admin kit and hosting bring their own routes and children

The web kit, the admin kit and lagrange_hosting SHALL each register a `Lagrange.Extension` that starts the processes they need and declares their public routes. A product that registers them SHALL start no kit or hosting process by hand and SHALL write no route for their endpoints beyond the one mount call.

#### Scenario: the kits' processes start without the product {#web-shell/FR-431/S1}
- **GIVEN** a product whose application starts no `LagrangeWeb.*` or `LagrangeAdminWeb.*` child
- **WHEN** it boots with the web kit and admin kit registered
- **THEN** the throttle counter, the identity announcement and the atlas feed are running

#### Scenario: hosting's public routes mount with the rest {#web-shell/FR-431/S2}
- **GIVEN** a product router that calls the extension mount once and hosting registered
- **WHEN** a request reaches `/gateway/v1/chat` and `/api/v1` with valid credentials
- **THEN** hosting's AI gateway and the web kit's API answer

### Requirement: `web-shell/FR-432` — an extension declares loopback-only routes

An extension MAY declare routes that SHALL be mounted only on the internal endpoint, with one call in the router that endpoint serves. A loopback route SHALL never be reachable on the public endpoint.

#### Scenario: the TLS ask is loopback only {#web-shell/FR-432/S1}
- **GIVEN** hosting registered and a product whose internal router calls the loopback mount
- **WHEN** a request for `/internal/tls/authorize` reaches the internal endpoint and the public endpoint
- **THEN** the internal endpoint answers it and the public endpoint returns 404

### Requirement: `web-shell/FR-433` — an extension declares endpoint plugs

An extension MAY declare plugs that a product's endpoint SHALL run, in registration order, before its router, with one call. A product SHALL need no plug of its own for framework behaviour.

#### Scenario: the cold-start plug runs from hosting {#web-shell/FR-433/S1}
- **GIVEN** hosting registered and a product endpoint that calls the plug mount and defines no cold-start plug
- **WHEN** a request reaches a stopped tenant application's host name
- **THEN** hosting's cold-start plug answers it as the product's plug did

### Requirement: `web-shell/FR-434` - every shell pipeline sends a content security policy

Each pipeline `shell_pipelines/1` defines SHALL set the default policy
on the response when it has no policy yet, so every page served through
any of them carries one, whichever of them a route pipes through first.
By default it SHALL be sent as `content-security-policy-report-only`, so
a page loads as it did and the browser only reports what the policy
would refuse. A product that names `shell_pipelines(enforce_csp: true)`
SHALL get the same policy as `content-security-policy` instead. A policy
already on the response in either header, such as one an endpoint's
`LagrangeWebKit.SecurityHeaders` set ahead of the router, SHALL be kept
as it is.

The default policy SHALL load scripts only from the endpoint's own and
static origins and by the hash of each inline script the shell's root
layout renders; its `script-src` SHALL hold neither `'unsafe-inline'` nor
`'unsafe-eval'`. It SHALL refuse plugins and keep `base-uri`,
`frame-ancestors` and `form-action` to the page's own origin.

A product SHALL extend the default by naming a function in
`shell_pipelines(csp:)`, asked on each request, that answers sources per
directive. Its sources SHALL be added to the default's for that directive,
and a directive the default lacks SHALL be added.

#### Scenario: every pipeline reports the default {#web-shell/FR-434/S1}
- **GIVEN** a router that calls `shell_pipelines()` with no `csp:` and no `enforce_csp:`
- **WHEN** a request passes through any one of its pipelines alone, including one that halts the request
- **THEN** the response carries the default policy exactly once, as `content-security-policy-report-only`, and no `content-security-policy` holds it

#### Scenario: every mounted page carries it {#web-shell/FR-434/S2}
- **GIVEN** that router with `lagrange_routes()`
- **WHEN** a `GET` reaches any route it mounts through a shell pipeline
- **THEN** the response carries the default policy as `content-security-policy-report-only`, whatever its status

#### Scenario: inline scripts run by hash, nothing else inline {#web-shell/FR-434/S3}
- **GIVEN** a page rendered in the shell's root layout with a client scope
- **WHEN** the response is read
- **THEN** the base64 SHA-256 of every `<script>` without `src` is a `script-src` source, and `script-src` holds neither `'unsafe-inline'` nor `'unsafe-eval'`

#### Scenario: a product extends the default {#web-shell/FR-434/S4}
- **GIVEN** `shell_pipelines(csp: {M, :extra, []})` where `M.extra/0` answers `frame-src https://frames.example` and `script-src 'sha256-X'`
- **WHEN** a page is served
- **THEN** `frame-src` is `https://frames.example`, and `script-src` holds every default source and `'sha256-X'`

#### Scenario: an endpoint's own policy wins {#web-shell/FR-434/S5}
- **GIVEN** an endpoint that plugs `LagrangeWebKit.SecurityHeaders` with its own `csp:` ahead of the router
- **WHEN** a page is served through a shell pipeline
- **THEN** the response carries only the endpoint's policy, and no `content-security-policy-report-only`

#### Scenario: a product enforces the default {#web-shell/FR-434/S6}
- **GIVEN** a router that calls `shell_pipelines(enforce_csp: true)` and `lagrange_routes(layouts:)`
- **WHEN** a request passes through any one of its pipelines alone, `:lagrange_layouts` included
- **THEN** the response carries the default policy exactly once, as `content-security-policy`, and no `content-security-policy-report-only`

### Requirement: `web-shell/FR-1950` — a product declares each experiment and flag in code, and a bad declaration stops the boot

A product SHALL declare each experiment as a module naming a key, a
version, two or more variants with integer weights that sum to 10 000, a
control variant among them, and the goals it counts; a flag SHALL be the
same declaration with exactly the variants `off` and `on`, `off` as the
control, and a rollout share in place of weights. The boot SHALL stop,
naming the module and the fault, when two declarations share a key, a key
or variant is not a lowercase identifier, the weights do not sum to
10 000, or the control is not one of the variants.

#### Scenario: a valid A/B/C declaration boots {#web-shell/FR-1950/S1}
- **WHEN** a product declares an experiment with variants `a`, `b`, `c` weighted 3334, 3333, 3333 and control `a`
- **THEN** the product boots and the experiment is listed with its three variants

#### Scenario: each fault stops the boot with the module's name {#web-shell/FR-1950/S2}
- **WHEN** the boot meets, one at a time, a duplicated key, weights summing to 9 999, a control outside the variants, and a variant named `Big Blue`
- **THEN** each boot stops and its message names the declaring module and that fault

### Requirement: `web-shell/FR-1951` — a variant comes from the query, then the conclusion, then the cookie, then the bucket

For a declared key the platform SHALL give a browser request the variant
from the first of: a query parameter `ab_<key>` (experiments) or
`ff_<key>` with `on` or `off` (flags) naming a declared variant; the
deployment's conclusion for that key; the browser's stored assignment of
the same version; and the browser's weighted bucket. A query or conclusion
variant SHALL be marked forced, and a query variant SHALL be stored so
the next request without the parameter keeps it. A query value that
names no declared variant SHALL be ignored, never refused, and an empty
one SHALL clear a stored forced variant. A request whose
user agent is a known crawler SHALL get the control, forced, and no
cookie. Reading a variant without enrolling SHALL return the stored or
forced variant, or nothing, and SHALL store nothing.

#### Scenario: each source wins over the ones after it {#web-shell/FR-1951/S1}
- **WHEN** requests carry every combination of a query variant, a conclusion, a stored assignment and a bucket
- **THEN** each request gets the variant of the first source present in the order query, conclusion, stored, bucket, and only query and conclusion variants are marked forced

#### Scenario: a forced variant sticks until it is cleared {#web-shell/FR-1951/S2}
- **WHEN** a browser opens `/?ab_front=b`, then `/`, then `/?ab_front=`, then `/`
- **THEN** the first two requests get `b` marked forced, and the last gets the browser's bucket variant, not forced

#### Scenario: an unknown query variant is ignored {#web-shell/FR-1951/S3}
- **WHEN** a browser opens `/?ab_front=zzz` for an experiment with variants `a` and `b`
- **THEN** the page is served with the stored or bucket variant and no error

#### Scenario: a crawler sees the control and gets no cookie {#web-shell/FR-1951/S4}
- **WHEN** a request with a search engine crawler's user agent reads an experiment whose control is `a`
- **THEN** it gets `a`, the response sets no assignment cookie, and nothing is counted

#### Scenario: peeking enrols nobody {#web-shell/FR-1951/S5}
- **WHEN** a browser with no stored assignment peeks at an experiment, and then a browser stored on `b` peeks
- **THEN** the first gets nothing and its response stores no assignment, and the second gets `b`

### Requirement: `web-shell/FR-1952` — the bucket is a deterministic weighted function of the visitor, the key and the version

A browser's bucket variant SHALL be a pure function of its visitor id,
the experiment's key and its version, landing in each variant with that
variant's share of weight. A stored assignment of the current version
SHALL win over a bucket computed from changed weights, so a weight change
moves only browsers not yet enrolled; a stored assignment of an older
version SHALL be discarded and the browser bucketed again.

#### Scenario: the same visitor, key and version give the same variant {#web-shell/FR-1952/S1}
- **WHEN** the bucket is computed twice for any generated visitor id, key, version and weights
- **THEN** both results are the same variant

#### Scenario: shares follow the weights {#web-shell/FR-1952/S2}
- **WHEN** 100 000 random visitor ids are bucketed into weights 5000/5000, 9000/1000, and 3334/3333/3333
- **THEN** each variant's share is within 1 percentage point of its weight's share

#### Scenario: enrolled browsers keep their variant through a weight change; a new version reshuffles {#web-shell/FR-1952/S3}
- **WHEN** a browser enrolled in `a` returns after the weights change from 5000/5000 to 1000/9000, and again after the version is bumped
- **THEN** the first return keeps `a`, and the second gets the bucket of the new version

### Requirement: `web-shell/FR-1953` — assignments live in one signed first-party cookie, and a response that read one is not shared

The platform SHALL keep a browser's visitor id and assignments in one
signed cookie that is HttpOnly, SameSite=Lax, Secure when the request is
HTTPS, lives 180 days, and holds no personal data. A cookie whose
signature fails SHALL be replaced as if absent, never refused; entries for
undeclared keys or older versions SHALL be dropped when the cookie is
next written; the cookie SHALL be written only when its content changed.
A response whose request read an assignment SHALL carry
`cache-control: private` and `vary: cookie`.

#### Scenario: a first visit writes the cookie with the required attributes {#web-shell/FR-1953/S1}
- **WHEN** a browser with no cookie opens a page that enrols it, over HTTPS
- **THEN** the response sets one assignment cookie, HttpOnly, SameSite=Lax, Secure, max-age 180 days, whose decoded value holds only a random visitor id and the assignment

#### Scenario: a tampered cookie is replaced, not refused {#web-shell/FR-1953/S2}
- **WHEN** a browser sends the cookie with one byte changed
- **THEN** the page is served, and the response sets a new cookie with a new visitor id

#### Scenario: stale entries are dropped and an unchanged cookie is not rewritten {#web-shell/FR-1953/S3}
- **WHEN** a browser holding entries for an undeclared key and for an older version opens a page, and then opens it again
- **THEN** the first response writes a cookie without those entries, and the second writes no cookie

#### Scenario: a response that read an assignment is private and varies by cookie {#web-shell/FR-1953/S4}
- **WHEN** one page reads an assignment and another reads none
- **THEN** the first response carries `cache-control: private` and `vary: cookie`, and the second's headers are unchanged

### Requirement: `web-shell/FR-1954` — a flag is on for its rollout share, and the deployment can force it

A flag SHALL be on for a browser when its variant is `on`, its bucket
landing on `on` for the declared rollout share of browsers. The deployment
SHALL be able to conclude any experiment at one of its variants, or force
any flag on or off, through the `LAGRANGE_EXPERIMENTS` setting
(`key=variant` pairs separated by commas), without a code change; a pair
naming an undeclared key or variant SHALL be logged as a warning at boot
and ignored.

#### Scenario: a 20% rollout turns on for about a fifth of browsers {#web-shell/FR-1954/S1}
- **WHEN** 100 000 random visitor ids read a flag with a 20% rollout
- **THEN** between 19% and 21% of them read it on

#### Scenario: the setting concludes and forces {#web-shell/FR-1954/S2}
- **WHEN** the deployment sets `LAGRANGE_EXPERIMENTS=front=b,preview=on,ghost=x` and browsers bucketed anywhere read `front` and `preview`
- **THEN** every browser reads `front` as `b` and `preview` as on, both forced, and the boot logs one warning naming `ghost`

### Requirement: `web-shell/FR-446` — a product's pages bind a session through one helper

The kit SHALL give a product's organization and invitation pages one call
that binds the session to an organization the platform admits, emits the
binding telemetry and answers where to go next, and SHALL answer the HTTP
status for a refused binding or a refused organization creation.

#### Scenario: a member enters an organization {#web-shell/FR-446/S1}
- **GIVEN** a member of an organization whose session stored a `:return_to`
- **WHEN** the product's page enters that organization
- **THEN** the session is bound to it, the binding is announced, and the answer is the stored path, taken out of the session

#### Scenario: a refused binding leaves the session alone {#web-shell/FR-446/S2}
- **WHEN** a person who is not a member enters an organization
- **THEN** the answer names the refusal, its status is 403, and the session names no organization

#### Scenario: a refused name comes back bounded {#web-shell/FR-446/S3}
- **WHEN** the creation form is built from a name longer than the bound
- **THEN** it holds the name cut to the bound

### Requirement: `web-shell/FR-435` — the identity surfaces read in the session's language

The submit buttons of the sign-in, registration and reset forms, the flash
that follows a sign-in, a confirmation or a reset, and the refusal flash of
an organization binding SHALL read in the session's language through the
kit's gettext domain. English stays the source text.

#### Scenario: the forms' buttons in Russian {#web-shell/FR-435/S1}
- **GIVEN** a session whose language is Russian
- **WHEN** the sign-in, registration and reset forms render
- **THEN** their buttons read the Russian translations of "Sign in", "Create account" and "Send instructions"

### Requirement: `web-shell/FR-436` — a password field takes the product's control

`IdentityForm` SHALL render a `:password_adornment` slot inside each password
field's box, given that input's id, and draw nothing there without it. The
control itself, such as a show-password button, is the product's.

#### Scenario: the slot is rendered per password field {#web-shell/FR-436/S1}
- **GIVEN** a parent that passes a `:password_adornment` slot
- **WHEN** the sign-in or registration form renders
- **THEN** the slot renders once per password input, given that input's id, and never for the email input

### Requirement: `web-shell/FR-437` — a confirmed person is offered a passkey by the browser

The first page a person reaches after confirming their address SHALL, when the
browser can create a passkey, open the browser's own passkey prompt, with no
dialog or notice of the kit's. A cancel, a failure or an unsupported browser
SHALL end the offer without a word.

#### Scenario: the offer after confirmation is native {#web-shell/FR-437/S1}
- **GIVEN** a person who has just followed their confirmation link
- **WHEN** the first eligible page renders
- **THEN** it carries the passkey offer's hook in native mode and no visible offer notice

### Requirement: `web-shell/FR-438` — a visitor's language choice is kept

A request carrying `locale=<code>` for a language the platform has SHALL set
a visitor's language for the session, ahead of the browser's header. A signed-in
person's stored language SHALL still decide their pages. A first confirmation
SHALL store the visitor's choice when there is one.

#### Scenario: a visitor chooses Russian {#web-shell/FR-438/S1}
- **GIVEN** a visitor whose browser asks for English
- **WHEN** they open `/?locale=ru` and then `/`
- **THEN** both pages are in Russian

### Requirement: `web-shell/FR-439` — the passkeys page returns to the page it was opened from

The passkeys page SHALL link back to the studio address given as `return_to`
when it is a path under `/workspace/studio`, and to `/workspace/studio`
otherwise.

#### Scenario: the chat it came from {#web-shell/FR-439/S1}
- **WHEN** a person opens `/account/passkeys?return_to=/workspace/studio?project=P%26conversation=C`
- **THEN** its back link is `/workspace/studio?project=P&conversation=C`

#### Scenario: another site is not a destination {#web-shell/FR-439/S2}
- **WHEN** `return_to` is `https://elsewhere.example/` or `//elsewhere.example/`
- **THEN** its back link is `/workspace/studio`

### Requirement: `web-shell/FR-1949` - the waking screens speak the visitor's language

Each page the cold start serves for a tenant host (starting, unavailable,
not published, and the banner on a saved copy) SHALL be in the first
language of the request's `Accept-Language` the platform translates,
in English otherwise, with `lang` set to match, and SHALL carry
`vary: accept-language`.

#### Scenario: a Russian browser gets the Russian starting screen {#web-shell/FR-1949/S1}
- **WHEN** a stopped host is requested with `Accept-Language: ru-RU,ru;q=0.9,en;q=0.8`
- **THEN** the 503 page has `lang="ru"`, the Russian title and heading, and `vary: accept-language`

#### Scenario: an unsupported or missing language gets English {#web-shell/FR-1949/S2}
- **WHEN** a stopped host is requested with `Accept-Language: de` or with none
- **THEN** the page is the English one with `lang="en"`

### Requirement: `web-shell/FR-1955` - a live link and back or forward paint at once

Under an element marked `data-optimistic-shell`, `live_optimistic` SHALL mark a pressed live link (`data-phx-link`) `aria-busy="true"` in the frame of the press, until the navigation ends. When the target location has a snapshot (`web-shell/FR-1956`), it SHALL paint that snapshot in the same frame, inert, in place of the live main view, and remove it when the live view has replaced the main view or the page-loading event ends; back and forward SHALL do the same for the location they land on. A press on a control SHALL keep its drawing at once and settling on the reply. Each paint SHALL record a `live_optimistic:paint` performance mark.

#### Scenario: a visited location paints before the server answers {#web-shell/FR-1955/S1}
- **GIVEN** a shell whose location `/b` was visited, and a server that answers navigation after 300 ms
- **WHEN** the person presses a live link to `/b`
- **THEN** the snapshot of `/b` is in the document and inert in the next frame, the live main view is hidden, and when the live view of `/b` arrives the snapshot is gone and the main view shown

#### Scenario: an unvisited location marks the link {#web-shell/FR-1955/S2}
- **GIVEN** a shell with no snapshot of `/c`
- **WHEN** the person presses a live link to `/c`
- **THEN** the link carries `aria-busy="true"` in the next frame, no snapshot is painted, and the mark is gone when the navigation ends

#### Scenario: back paints the previous location {#web-shell/FR-1955/S3}
- **GIVEN** a shell where the person moved from visited `/a` to `/b`
- **WHEN** the person goes back
- **THEN** the snapshot of `/a` is painted before the live view of `/a` arrives

### Requirement: `web-shell/FR-1956` - visited locations are cached per scope and build

`live_optimistic` SHALL keep, for each location rendered inside a shell, a snapshot of its main view in IndexedDB under the SHA-256 digest of the shell's `data-optimistic-scope`, the shell's `data-optimistic-build` and the location's path and query, with the record keys its `data-optimistic-record` elements name. It SHALL refresh a location's snapshot after the live view changes it, keep at most 50 locations per scope by last visit, and read a snapshot without waiting on storage. With `data-optimistic-prefetch` on the shell, hovering or focusing a live link to a location without a snapshot SHALL fetch that location's page once per page view and keep its main view as the snapshot.

#### Scenario: one location's snapshot is read back under its key {#web-shell/FR-1956/S1}
- **GIVEN** a snapshot of `/b` stored under scope `u1:t1` and build `v1`
- **WHEN** the snapshots are opened for the same scope and build
- **THEN** the snapshot of `/b` is returned with its records

#### Scenario: the least recently visited location leaves past the limit {#web-shell/FR-1956/S2}
- **GIVEN** 50 locations stored
- **WHEN** a 51st is stored
- **THEN** the location visited least recently is gone and the other 50 remain

#### Scenario: a hovered link is fetched once {#web-shell/FR-1956/S3}
- **GIVEN** a shell with `data-optimistic-prefetch` and no snapshot of `/c`
- **WHEN** the person hovers the live link to `/c` twice
- **THEN** `/c` is fetched once and its snapshot is stored

### Requirement: `web-shell/FR-1957` - the server invalidates snapshots by record

A live view SHALL be able to push the event `live_optimistic:invalidate` with `records`, a list of the record keys a change touched; `live_optimistic` SHALL drop every snapshot naming one of them, and every snapshot when the event carries `all: true`. A shell whose `data-optimistic-build` differs from the stored build SHALL drop every snapshot before reading one.

#### Scenario: a changed record drops the snapshots naming it {#web-shell/FR-1957/S1}
- **GIVEN** snapshots of `/rows` naming `tenant:t1:row:7` and of `/other` naming `tenant:t1:row:8`
- **WHEN** the live view pushes `live_optimistic:invalidate` with records `["tenant:t1:row:7"]`
- **THEN** the snapshot of `/rows` is gone and that of `/other` remains

#### Scenario: a new build drops every snapshot {#web-shell/FR-1957/S2}
- **GIVEN** snapshots stored under build `v1`
- **WHEN** a shell with build `v2` opens the snapshots
- **THEN** none of them is returned

### Requirement: `web-shell/FR-1958` - offline, visited locations open read-only

`LiveOptimistic.ServiceWorker` SHALL serve the package's service worker at `/live_optimistic_sw.js` with `Service-Worker-Allowed: /` and no caching, and pass every other request on. The service worker SHALL keep same-origin scripts, styles, fonts and manifests the page lists, answer them from that cache and refresh them, and answer a navigation the network cannot answer with the app shell the page stored: its document with the shell element emptied. Opened that way, `live_optimistic` SHALL paint the location's snapshot inert inside the shell and show every element marked `data-optimistic-offline-badge`, or show every element marked `data-optimistic-unsaved` when the location has no snapshot, and reload when the browser comes back online. A connected page that goes offline SHALL show the badge until it is online again.

#### Scenario: a visited location opens offline {#web-shell/FR-1958/S1}
- **GIVEN** a page that stored its shell and a snapshot of `/b`, and a server that no longer answers
- **WHEN** the person opens `/b`
- **THEN** the snapshot of `/b` is shown inert with the offline badge, and no control in it sends anything

#### Scenario: an unvisited location says it was not saved {#web-shell/FR-1958/S2}
- **GIVEN** the page of S1
- **WHEN** the person opens `/never`
- **THEN** the shell is empty and the unsaved notice is shown

#### Scenario: the worker is served once and other paths pass {#web-shell/FR-1958/S3}
- **WHEN** a request for `/live_optimistic_sw.js` and one for `/other` pass the plug
- **THEN** the first is answered with the worker's JavaScript, `Service-Worker-Allowed: /` and `Cache-Control: no-cache`, and the second goes on unchanged

### Requirement: `web-shell/FR-1959` - an offline press is queued and replayed in order

Under a shell, a press made while the live socket is disconnected SHALL be drawn as pending with `data-optimistic-queued`, put in an outbox with an `optimistic_key` unique to it in its payload, and sent in press order when the view reconnects, each after the previous one's reply. An accepted reply SHALL settle it; a refusal, a failure or a press whose element left SHALL restore the drawing, run its `:refused` command, and show the reply's `reason` in the first element marked `data-optimistic-refusal`. A control with `offline: "decline"`, or a page without a shell, SHALL decline the press as before. While the outbox holds a press, leaving the page SHALL ask the browser to confirm. The client SHALL apply no queued press as a settled value before its reply.

#### Scenario: queued presses replay in order {#web-shell/FR-1959/S1}
- **GIVEN** an outbox holding presses A then B
- **WHEN** the view reconnects
- **THEN** A is sent, B is sent only after A's reply, and each carries its own `optimistic_key`

#### Scenario: a refused replay restores and tells why {#web-shell/FR-1959/S2}
- **GIVEN** an outbox holding press A
- **WHEN** the view reconnects and the server answers `%{ok: false, reason: "No right to change fields"}`
- **THEN** A's drawing is restored and the refusal element shows "No right to change fields"

#### Scenario: a declining control keeps today's behaviour {#web-shell/FR-1959/S3}
- **GIVEN** a shell and a control with `offline: "decline"`
- **WHEN** it is pressed while disconnected
- **THEN** nothing is queued or sent, the drawing does not change, and the notice is shown

### Requirement: `web-shell/FR-1960` - the cache holds the least data and one scope

`live_optimistic` SHALL store snapshots, the app shell and the cached assets of one scope at a time: a shell whose scope digest or build differs from the stored one, a shell with an empty scope, and a press on an element marked `data-optimistic-forget` SHALL delete them all before anything else is stored. A snapshot and the stored shell SHALL hold no content of an element marked `data-optimistic-sensitive`, no password value, no CSRF token, no script, no `id` and no `phx-` or `data-phx-` attribute.

#### Scenario: another tenant reads nothing of the first {#web-shell/FR-1960/S1}
- **GIVEN** snapshots stored under scope `u1:t1`
- **WHEN** a shell with scope `u1:t2` opens the snapshots
- **THEN** none of `u1:t1`'s snapshots is returned and none remains stored

#### Scenario: sign-out wipes the cache {#web-shell/FR-1960/S2}
- **GIVEN** stored snapshots and a sign-out link marked `data-optimistic-forget`
- **WHEN** the person presses it
- **THEN** no snapshot, stored shell or cached asset remains

#### Scenario: a sensitive field never reaches storage {#web-shell/FR-1960/S3}
- **GIVEN** a location showing an element marked `data-optimistic-sensitive` with text `IBAN DE00`, a password input with a value, and a CSRF token input
- **WHEN** its snapshot is stored
- **THEN** the stored snapshot contains none of them
