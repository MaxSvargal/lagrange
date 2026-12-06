## Why

The catalog item `contact`
(`packages/lagrange_gen/lib/lagrange_gen/items/contact/item.yaml:5`)
requires `owner_area`, a page at `/owner` behind one shared
`ADMIN_PASSWORD`, and lists messages at `/owner/messages`. Axonn's
planner may no longer plan `owner_area` or an item that requires it
(`axonn@efff30334:openspec/changes/archive/2026-12-06-state-favicon-admin-and-legibility-rules/proposal.md:37`),
so every site Axonn planned since 2026-11-30 that wanted a contact form
shipped with none: five on production on 2026-12-06. The `mail` and
`sms` items require `owner_area` too
(`packages/lagrange_hosting/priv/items/mail/item.yaml:8`), so no Axonn
site can send mail either, and the platform's mail gate replaces any
`Reply-To` an application sets
(`packages/lagrange_hosting/lib/lagrange/hosting/mail/sender.ex:84`), so
an owner could not answer a sender from the mail even with one.

The owner decided on 2026-12-06. Asked "Build the contact form this
way: rows, email to the owner, inbox behind sign-in?", the owner
answered "Yes".

## What Changes

- **`contact` needs accounts, not the owner area (`platform/FR-355`).**
  The item requires `accounts`. No catalog item requires `owner_area`
  any more (`contact`, `mail`, `sms`); `owner_area` itself stays for the
  applications that have it. The catalog summary line names the form,
  the owner's email and the inbox behind sign-in. Regenerating `contact`
  in an application built with `owner_area` moves its message list to
  the inbox and keeps every message; until then it works as it was
  generated.
- **A message is a row first (`platform/FR-356`).** The form stores
  each valid message before any mail is tried, so a mail failure never
  loses one. The sender sees a clear confirmation; a refused message
  keeps what they typed. A line under the form says what is kept, why,
  and for how long.
- **The owner gets an email per message (`platform/FR-357`)** through
  the application's mailer, sent to every account with the `owner` or
  `admin` role, with `Reply-To` the sender's address. With no mail
  service configured nothing is sent and the row stays; the inbox marks
  a message that was not emailed.
- **The inbox sits behind the application's sign-in
  (`platform/FR-358`).** `/inbox` opens only for a signed-in account
  with the `owner` or `admin` role. An account's role is set only by a
  command on the application's server. No `/owner`, no
  `ADMIN_PASSWORD`.
- **Spam is stopped without a CAPTCHA (`platform/FR-359`):** a field
  hidden from people, a limit per client address, and server-side
  validation.
- **Messages expire (`platform/FR-360`):** a message older than the
  retention period, 12 months unless configured, is deleted once a day.
- **The mail gate keeps an application's `Reply-To`
  (`sandbox/FR-1578`)**, and uses the project's reply-to only for a
  message that has none.

## Non-Goals

- How the person who ordered an Axonn site gets the `owner` role on it.
  This change gives the application the role and a server-side command
  that grants it; Axonn decides when and for which address to run it.
- Axonn's planner prompt, method and sandbox prewarm (`swoosh`,
  `gen_smtp`): Axonn's change, after this one lands.
- Removing the `owner_area` item or rewriting applications that use it
  for anything but contact messages.
- Answering a sender from inside the application, threads, attachments,
  read state, or exporting messages.
- A CAPTCHA, a third-party spam service, or any script the form loads
  from another site.
- Moving `contact` out of `lagrange_gen` with the record pages
  (`move-the-pages-out-of-the-platform`): it moves as it is then.

## Metric

- Axonn-planned sites that asked for a contact form and shipped one: 0
  of 5 on 2026-12-06; target every one planned after this lands.
- Messages lost when mail fails: 0, checked by `platform/FR-357/S3`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-355` to `platform/FR-360`, the contact item
  and what an application generated with it does.
- `hosting`: `sandbox/FR-1578`, the mail gate keeps an application's
  `Reply-To`.

## Impact

- `lagrange_gen`: `items/contact/item.yaml`,
  `Mix.Tasks.LagrangeGen.Gen.Contact` and what it writes (the message
  resource gains a filtered flag and an emailed time; a mailer, a
  notifier, an inbox controller, a retention process, the generated
  contact test), the accounts templates (`role` on the user, a grant
  task, return after sign-in, a per-kind window in the limiter), and a
  new contact golden.
- `lagrange_hosting`: `priv/items/mail/item.yaml`,
  `priv/items/sms/item.yaml`, `Lagrange.Hosting.Mail.Sender.rewrite/2`.
- Generated applications gain `swoosh` and `gen_smtp`, both already in
  the kernel's lock.

## Consumers

- Axonn: `apps/axonn/lib/axonn/design/catalog.ex` lists the catalog,
  summary line included, to the planner, and
  `axonn@efff30334:apps/axonn/lib/axonn/build/roles/planner/method.md:165` forbids
  `contact` today because it requires `owner_area`.
- Reelsberry: none until it generates sites with a contact form.

Cost: one item's generator grows by a mailer, a notifier, an inbox and
a retention process; the accounts templates gain one attribute and one
task; the mail gate keeps one header.
Escape hatch: an application edits or deletes any file the generator
wrote; it is plain Phoenix, Ash and Swoosh code in the application.
