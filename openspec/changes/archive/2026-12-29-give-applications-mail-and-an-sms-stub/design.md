## Context

The relay of `deployment/FR-364` listens on loopback and gives a login
per product mail domain. A tenant application runs in a sandbox
container, so it cannot reach loopback, and the relay has no notion of a
project, a month or a cap. Axonn wants a person's application to send
mail with standard Phoenix code, to see every message's fate, and never
to lose a message because a cap was hit.

Reuse record: the relay and its adapter (`accounts/FR-085`), the
kernel's `:sms` direction and connection model (`platform/FR-289` to
`platform/FR-295`), the exchange log's redaction (`platform/FR-285`),
the AI token's delivery of per-project names (`Lagrange.Hosting.AiToken`),
and the catalog's item declarations. New: one listener, one resource,
one endpoint, one callback.

## Decisions

### D1 A platform submission gate, not direct relay access

The gate is a gen_smtp server inside the hosting application, bound to
the sandbox bridge address. It authenticates the project's login,
writes the outcome row, counts, and hands an accepted message to the
relay adapter on loopback with the gate's own relay login.
Alternatives: open the relay on the bridge with one SASL login per
project (rejected: Postfix can defer or reject over a cap but not hold
and report per project, and every project becomes a Postfix map entry
written at converge); an HTTP mail API (rejected: the application would
need a platform client instead of Swoosh's SMTP adapter).

### D2 Held means accepted, kept and reported

Over the cap the gate answers 250 to the application and stores the
message with outcome `held`. A scheduled job releases held messages in
order when the month turns or the cap rises, and marks any held longer
than 7 days `expired`. A relay 5xx is `refused` with the reply line; a
4xx after the adapter's retries is `failed`. This follows the product
rule: the person's action is never refused over a limit the platform
can hold.

### D3 Standard names

`SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM`,
`MAIL_REPLY_TO`, `MAIL_MONTHLY_MESSAGES`, `SMS_URL`, `SMS_TOKEN`. No
`LAGRANGE_` prefix, matching `host-tenant-apps-on-standard-names`.

### D4 The SMS stub is an endpoint, not a module in the application

`POST SMS_URL` with `{to, text}` and `SMS_TOKEN` runs the kernel's
`Directions.Sms.validate/1`, then delivers through the project
organization's default `:sms` connection when one exists, and otherwise
records outcome `not_sent`. Alternative: a stub module generated into
the application (rejected: the platform could not show the texts, and
switching to a real provider would need a code change in every app).

### D5 The sender callback

`mail_sender(project) :: %{name, address, reply_to} | nil` on
`Lagrange.Hosting.Extension`, optional. The gate rewrites `From` to that
address and keeps the application's display name only when it matches;
the relay permits only the platform's application domain.

## Risks

- Held mail can pile up for a busy project. The 7-day expiry bounds it,
  and the outcome rows name every expired message.
- The gate is one more listener on the bridge. It refuses any login but
  a project's, and the egress rules keep it off the public interface.

## Open questions

1. **What is the default monthly cap?** Options: (a) a fixed 1,000
   messages per project; (b) the product's plan sets it through
   `metering/FR-041`, 1,000 when unset; (c) no cap. Recommendation:
   (b). A person on a paid plan gets the plan's number and a free
   project still sends real mail.
2. **Which address does mail come from before a person verifies a
   domain?** Options: (a) `<project>@<platform application domain>`
   with reply-to the owner's address; (b) refuse to send until a domain
   is verified. Recommendation: (a). The person's first test mail
   arrives, and replies reach them.
3. **Is held mail released automatically when the month turns?**
   Options: (a) yes, oldest first; (b) only after the person confirms.
   Recommendation: (a), with the card showing it was held. A person
   who wanted it sent should not have to come back.
