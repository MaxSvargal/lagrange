## Context

See proposal.md, Why. Read on Lagrange `fa7d157341` and Axonn
`efff30334`, 2026-12-06.

- `mix lagrange_gen.gen.contact` writes `<App>.Content.ContactMessage`
  (name, email, message, `inserted_at`), a `/contact` page whose form
  posts to `ContactController.create`, which redirects to a checked
  `return_to` with a flash, and `/owner/messages` in the `:owner` scope
  that `gen.owner_area` adds (`ADMIN_PASSWORD`, HTTP basic). Its test
  module covers send, refuse, the redirect and the owner page.
- `accounts` writes `User` (AshAuthentication password strategy, no
  email confirmation, no role), `Who` (the role there is an
  organization membership's, only with organizations),
  `Accounts.Limiter` (ETS, kinds `email: 5` and `address: 20` in one
  configured window, default 60 s), `ClientAddress` (trusted proxies
  through `LagrangeApp.RemoteIp`) and `Accounts.Notices` (sends through
  `<App>.Mailer` when that module exists).
- A generated application has no mailer, no Oban and no Swoosh unless an
  item adds them. The `mail` item (`platform/FR-344`) delivers
  `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`,
  `MAIL_FROM` and `MAIL_REPLY_TO`; nothing in the generated code reads
  them yet. The gate's `Sender.rewrite/2` drops every `Reply-To` the
  application set.
- The generated tests run on the kit: `<App>Web.ConnCase` is
  `use LagrangeTestKit.ConnCase`, and `PhoenixTest` drives the pages.

## Goals / Non-Goals

**Goals:** the decisions below, each graded by the scenarios of
`platform/FR-355` to `FR-360` and `sandbox/FR-1578`. Enforced by the
generated application's contact suite, which
`packages/lagrange_gen/test/lagrange_gen/contact_suite_test.exs` runs in a
generated application, by the generator test `contact_test.exs`, and by
the gate's `sender_test.exs`.

**Non-Goals:** a site-wide admin area beyond the inbox; organization
roles opening the inbox; a job runner in applications that have none.

## Decisions

### D1. The role is the account's own, granted on the server

`User` gains `role`, an atom attribute that is nil or one of `:owner`
and `:admin`, accepted only by a new update action `:grant_role`. No
policy authorizes that action for any actor, so it runs only from server
code with `authorize?: false`. The domain gains
`grant_role(email, role)`, and the application a mix task
`mix <app>.grant_role EMAIL ROLE` that calls it; in a release the same
function runs through `bin/<app> eval`. `AGENTS.md`'s accounts section
names both.

The membership role of `organizations` does not open the inbox: an
organization's owner there is a customer of the site, not its owner.

Alternatives: (a) the first account to sign up becomes the owner:
refused, any visitor who signs up first reads every message; (b) an
`OWNER_EMAIL` setting that makes the account with that email the owner:
refused, accounts confirm no email, so whoever registers the address
first holds the role; (c) the organization role: refused, above. Each
leaks personal data, which the product rule names as harm.

### D2. Store, then mail, in the request

`ContactController.create` validates, stores the row through the
`:submit` action, then calls `<App>.Content.ContactMail.deliver(message)`
and redirects with the confirmation whatever it returns. `deliver/1`
reads the recipients (accounts with a role), builds one Swoosh email
per recipient with `reply_to` the sender, sends through
`<App>.Mailer`, and on any `{:ok, _}` sets the row's `emailed_at`. An
exception or `{:error, _}` is logged with the message id and leaves
`emailed_at` nil. The inbox shows "not emailed" where it is nil.

The send runs in the request: one message, a bounded SMTP timeout
(Swoosh's adapter default), no new process to supervise or to drain in
tests. Alternative: a `Task` per send: refused, a lost task leaves no
trace and the test assertions race.

### D3. The mailer is the application's, configured from the mail item's names

`gen.contact` creates `<App>.Mailer` (`use Swoosh.Mailer`) when the
application has none, adds `swoosh` and `gen_smtp`, and appends to
`config/runtime.exs` a block that configures the SMTP adapter only when
`SMTP_HOST` is set, from the names `platform/FR-344` delivers, with
`MAIL_FROM` as the sender. `config/test.exs` sets
`Swoosh.Adapters.Test`. "No mail service configured" is: no adapter in
the mailer's configuration; `deliver/1` then sends nothing.
`Accounts.Notices` keeps working and now finds a mailer.

### D4. The inbox

`get "/inbox", InboxController, :index` in a scope with a new
`:owner_account` plug, written by `gen.contact` into the router. The
plug reads `conn.assigns.who.user`: nil redirects to `/sign-in` with
`return_to` `/inbox` put in the session; a user whose `role` is nil
answers 403 with a plain page. `AuthController.sign_in` redirects to a
session `return_to` that is a local path (the check `ContactController`
already has, moved to one function both call), else `/`. The page lists
messages newest first, then "Filtered as spam" with the filtered ones,
each with name, `mailto:` address, time, text and "not emailed" where
`emailed_at` is nil. The owner reads it with `authorize?: false` inside
the plug-guarded controller, as the earlier owner page did.

### D5. Spam

- Honeypot: an input `message[website]` in a wrapper that is
  `position:absolute; left:-10000px`, `aria-hidden="true"`,
  `tabindex="-1"`, `autocomplete="off"`, labelled "Leave this empty".
  Filled: the row is stored with `filtered: true`, no mail, and the
  normal confirmation. Kept rather than dropped, so a person whose
  browser filled it loses nothing.
- Rate: `Accounts.Limiter` gains the kind `contact` with limit 5 and a
  per-kind window (`contact: 600_000` ms; the others keep the configured
  window). The controller hits `{:contact, ClientAddress.client(conn)}`
  before storing; `{:wait, seconds}` answers 429 with the page.
- Validation: the resource's constraints and email match stay; the
  server is the authority, the browser's `required` and `maxlength`
  only help.

A refusal (validation or rate) renders the contact page with status 422
or 429 and the submitted values in the form, instead of redirecting,
so nothing typed is lost; a session flash cannot carry 5000 characters
inside the 4 KB cookie.

### D6. Retention

`<App>.Content.ContactRetention`, a GenServer in the application's
supervision tree, calls `purge(DateTime.utc_now())` at start and every
24 hours. `purge(now)` bulk-destroys messages whose `inserted_at` is
before `now` minus `config :<app>, :contact_retention_months` (12). The
consent line reads the same setting. Tests call `purge/1` with a moved
`now`; `config/test.exs` starts no timer (`contact_retention_start:
false`). Alternative: an Oban cron job: refused, Oban is in an
application only with `subscriptions`, and a daily delete needs no
queue.

### D7. Moving an application built with `owner_area`

`gen.contact` is idempotent. In an application whose router has
`get "/messages", ContactController, :index` in the owner scope, it
removes that line and the `/owner/messages` link from `OwnerHTML`, adds
the inbox, and extends `ContactMessage` with `filtered` (default false)
and `emailed_at` (nil) through `LagrangeGen.ensure_resource`'s parts, so
the application's `mix ash.codegen` writes an additive migration and
existing rows stay. `ContactHTML.index` and `Contact.messages` move to
the inbox. Until the generator runs again, the application keeps the
earlier code and keeps working.

### D8. The catalog

`items/contact/item.yaml`: `requires: [accounts]`; summary "A contact
form: each message is stored, emailed to the site's owner, and read in
an inbox behind sign-in."; the next step names `/inbox` and the grant
command. `lagrange_hosting`'s `mail` and `sms` items: `requires: []`.

## Reuse record

| Candidate | Found | Used |
|---|---|---|
| `<App>.Accounts.Limiter` | accounts template, ETS limiter with kinds | yes, a `contact` kind with its own window |
| `<App>Web.ClientAddress` / `LagrangeApp.RemoteIp` | accounts template | yes, the rate key |
| `<App>.Accounts.Notices` | sends through `<App>.Mailer` when loaded | its shape for `ContactMail`; it gains a mailer from D3 |
| `Swoosh` + `gen_smtp` | in the kernel's lock; `Lagrange.Mailer` in the kernel | Swoosh in the application; not the kernel's mailer, the kernel is no dependency of a generated application |
| `Lagrange.Hosting.Mail.Sender.rewrite/2` | gate rewrite | changed by one rule (`sandbox/FR-1578`) |
| `ContactController.return_to/1` | local-path check | moved to one function shared with sign-in |
| Oban / AshOban | added only by `subscriptions` | not used, D6 |
| `LagrangeTestKit.ConnCase`, `PhoenixTest` | the generated tests' base | yes |
| a CAPTCHA (hCaptcha, Turnstile) | none in the tree | not used: third-party script, personal data leaves the site |

## Risks / Trade-offs

- [The owner has no role until someone runs the grant] → the generator's
  next step says so; an empty recipient list stores and marks "not
  emailed", so nothing is lost meanwhile. How Axonn grants it is Axonn's
  decision (proposal, Non-Goals).
- [A kept `Reply-To` lets an application point replies anywhere] → the
  `From` stays the project's, the gate still counts and holds each
  message, and a reply goes only where the reading person sends it.
- [ETS limit is per node] → a site runs one node; at more, the limit is
  per node, which still bounds a flood.
- [A synchronous send adds the SMTP round trip to the sender's wait] →
  one message to the local gate; the confirmation does not depend on it.
- [`move-the-pages-out-of-the-platform` moves `lagrange_gen` pages to
  Axonn] → the generator moves as it is.

## Forward review

### Related changes

- `give-applications-mail-and-an-sms-stub` (approved, done): the names
  D3 reads and the gate D5's `Reply-To` rule changes; this change
  depends on it.
- `give-the-owner-every-record-it-manages` (approved, blocked): owner
  pages in `/owner`; untouched, its owner pages are for other entities.
- `send-mail-through-a-host-mail-relay`, `...-smarthost-...`,
  `send-organization-mail-...`: the host side under the gate; untouched.
- `write-each-generated-form-fact-in-one-place`: generated forms; the
  contact form is written by its item, not by a plan operation, so it
  is not in that change's scope.

### Options

One-way door: an attribute on every generated `User` and the meaning of
the `owner` and `admin` roles in generated applications, which Axonn's
guide already promises.

Criteria, in order: no stranger reads messages; the owner gets in
without a developer where possible; smallest code.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Role on the account, granted on the server (D1) | one attribute, one action, one task | none | owner waits for a grant | ~60 |
| `OWNER_EMAIL` claims the role at sign-up | one setting | none | takeover by registering the address first | ~30 |
| Reuse `owner_area`'s `ADMIN_PASSWORD` | none | none | the owner decided against it | 0 |
| Choice | D1 | | | |

Switch if: accounts gain email confirmation; then `OWNER_EMAIL` can
grant the role once its address is confirmed.

### Load and time budget

One insert, one select of role holders and one SMTP send per message;
the limit caps it at 5 per address per 10 minutes. The daily purge is
one bulk delete on `inserted_at`.

### Complexity

O(messages) per inbox view and purge; no paging at today's size (tens
of messages per site). Paging is the step after.

### Resource bounds

One GenServer with one timer; one ETS row per client address in the
limiter's table, expired on the next hit in the window. A crash of the
retention process restarts it and purges again.

### Recursion and re-entry

`gen.contact` run again finds its marks and changes nothing (D7). The
purge is idempotent.

### Failure and degraded mode

Mail down: rows kept, marked not emailed, confirmation shown. Database
down: the form's request fails as every page does; nothing is mailed
for a row that was not stored.

### Security and tenancy

The inbox opens only for a role holder; no web action writes `role`;
`ADMIN_PASSWORD` is gone from new applications. Honeypot and rate keep
the table from filling. The sender's address appears only in the
owner's mail and the inbox. Retention deletes old personal data.

### Public interface

New in generated applications: `/inbox`, `mix <app>.grant_role`,
`<App>.Accounts.grant_role/2`, `config :<app>, :contact_retention_months`.
`/owner/messages` leaves on regeneration. The catalog's `contact`
requires `accounts`. The gate keeps `Reply-To`.

### Observability

A failed send logs `contact mail not sent` with the message id; the
inbox shows "not emailed". The gate's outcome rows count each message.

### Second and third step

Email confirmation lets `OWNER_EMAIL` grant the role; the inbox can
then gain read state and paging. Other items that need an owner page
use the same role and plug.

### Grounding

`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.contact.ex`,
`packages/lagrange_gen/priv/templates/accounts/{user,who,limiter,client_address}.ex`,
`packages/lagrange_gen/priv/templates/accounts/owner/notices.ex`,
`packages/lagrange_hosting/lib/lagrange/hosting/mail/sender.ex:68`,
`packages/lagrange_hosting/priv/items/mail/item.yaml`, Axonn
`openspec/changes/archive/2026-12-06-state-favicon-admin-and-legibility-rules/proposal.md`.
