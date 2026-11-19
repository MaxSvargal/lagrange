## Context

See proposal.md - Why. Today:

- `@subject` (`packages/lagrange_kernel/lib/lagrange/product/dsl.ex:101-116`)
  declares `default:` as a boolean, "whether it is on before a person
  answers".
- `Declaration.default?/1` (`product/declaration.ex:73-75`) answers it,
  with `:payment_due` always on.
- Recipients: `declared_recipients/4` (`accounts/notification.ex:64-90`)
  adds every member when `default?/1`, minus those who turned email off
  (`by_default/4`, read through `NotificationPreference`'s
  `declined_email_for`, `notification_preference.ex:238`).
- Channels: `channels/4` (`accounts/notification.ex:121-149`) uses the default for
  email only; a messenger channel needs an explicit answer and an enabled
  link, else `{:email, nil}`.
- Channel availability is release-wide: `available?/1`
  (`product/declaration.ex:92-95`) drops a channel whose adapter answers
  `available?/0` false at load (`product/declaration.ex:29-47`; Telegram's is
  `telegram.ex:22-23`).
- `accounts/FR-011` says a missing record means silence, while
  `platform/FR-035` and the kernel already apply a declared default on
  email. `scr/001-accounts-fr-011-forbids-the-declared-default.md` narrows
  `accounts/FR-011`: absence means the product's declared default, and
  silence without one; no record is ever written for the person. This
  change builds on that reading for each channel, and the person can
  always override it (`accounts/FR-041`).

## Goals / Non-Goals

**Goals:**

- Per-channel defaults for every subject, from the declaration only.
- No preference rows written by the platform.
- An organization-level "this channel cannot deliver here" that falls back
  to email instead of losing the notification.

**Non-Goals:**

- Administrator defaults per organization.
- Reordering channels or a per-subject fallback channel other than email.

## Decisions

**D1. `default:` takes `boolean | [atom]`, normalized at compile time.**
The Spark schema type becomes `{:or, [:boolean, {:list, :atom}]}`;
`Lagrange.Product.Subject` gains `default_channels: [atom()]`, set by a
transformer: `true -> [:email]`, `false -> []`. `default?/1` stays and means
`default_channels(subject) != []`. A verifier fails the compile for a
default channel that is neither `:email` nor a declared channel.
Alternative: a separate `channels:` key. Rejected: two keys for one
question invite contradictions (`default: false, channels: [:email]`).
Enforcement: `accounts/FR-092/S4`, `accounts/FR-094/S1`.

**D2. Read-time default, per channel.** `channels/4` becomes, per declared
channel `c`, `Map.get(answers, c, c in Declaration.default_channels(subject))`.
A messenger channel still needs its address; the addressless case is
`keep-in-app-notifications-in-an-inbox`'s D3 and does not block this one.
`by_default/4` takes the subject's default channels and drops a member only
when they turned off every one of them, through a new read
`NotificationPreference.declined_on` (arguments `tenant_id`, `subject`,
`subject_ref`, `channels`), which generalizes `declined_email_for`.
Alternative: seed preference rows with `switch_on_unless_answered`
(`notification_preference.ex:135-149`), as the audit suggested. Rejected:
rows are written at one moment and miss later members and subjects, and a
seeded row reads as the person's own answer, which `accounts/FR-011` forbids
the platform to fake.
Enforcement: `accounts/FR-092/S1` to `S3`.

**D3. `available_for?(tenant_id)` is an optional adapter callback.**
`Declaration.available_for?(channel, tenant_id)` calls it when exported,
else answers `true`. In `channels/4`, a channel that answers `false`
becomes `{:email, nil}`, the same fallback as an unlinked messenger
(`accounts/notification.ex:138-141`), and `Enum.uniq/1` keeps one email. The
release-wide `available?/0` stays as is. Alternative: hide such channels
from settings only. Rejected: a person's earlier answer would still route
notifications into nothing.
Enforcement: `accounts/FR-093/S1` and `S2`.

### Reuse record

- `@subject`, `Lagrange.Product.Subject`, `Declaration.default?/1`:
  extended, not replaced.
- `NotificationPreference.declined_email_for`: generalized as `declined_on`;
  the old action stays for its callers until a cleanup.
- `switch_on_unless_answered` (`notification_preference.ex:135-149`):
  considered for seeding (D2), rejected.
- `Spark.Dsl.Transformer` and `Spark.Dsl.Verifier`: the kernel already uses
  both for the product declaration; reused for normalization and the
  compile check.
- RESHER change 177's seeding: replaced by D2 for any product.

## Risks / Trade-offs

- [A product sets a noisy default] -> it is the product's declaration, and
  every person can turn it off per channel (`accounts/FR-041`).
- [`available_for?/1` is slow, e.g. a database read per call] -> it is
  called once per recipient and channel; the guide asks adapters to read a
  cached value. `connect-an-organization-to-outside-providers` answers it
  from one indexed read per organization.

## Migration Plan

No data migration. Existing boolean defaults normalize to today's
behaviour. Rollback restores the boolean type; a product that declared a
list must revert to a boolean first.

## Open Questions

- SCR-001 (`scr/001-accounts-fr-011-forbids-the-declared-default.md`) is
  proposed: the orchestrator decided on 2026-11-19 to narrow
  `accounts/FR-011` as it recommends. Until it is accepted and its
  MODIFIED delta lands in this change, the change is not approvable.

## Forward review

### Related changes

`mix gatehouse.openspec.related "default channel subject notification preference"`:
`accounts/FR-011` (narrowed by SCR-001), `accounts/FR-041` (unchanged),
`accounts/FR-043` (the fallback reused), `accounts/FR-045` (urgent
subjects, unchanged), `platform/FR-035` (the declaration, extended).
Siblings: `keep-in-app-notifications-in-an-inbox` (the `:in_app` channel a
default most often names), `connect-an-organization-to-outside-providers`
(answers `available_for?/1` for provider-backed channels).

### Options

One-way door: the `default:` type in the product DSL and the
`available_for?/1` callback are a public interface every product writes.

Criteria, in order: today's declarations read the same; the person's
answer wins; no rows written for the person; one way to declare a subject.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Extend `default:` to a channel list, read-time default (chosen) | low | one extra list check per channel | none beyond the type change | ~180 |
| B. Seed rows via `switch_on_unless_answered` (reuse, audit's suggestion) | low | rows per member x subject x channel | misses later members; fakes the person's answer | ~120 |
| C. Organization-level defaults table | high | one read per notification | an admin decision the person cannot see | ~400 |
| Choice | A | | | |

Switch if: an operator asks for organization-level defaults; then C layers
on top of A as a second source read before the declaration.

### Load and time budget

One extra list membership per channel and recipient, and one
`available_for?/1` call per channel and recipient, off the request path
(notifications run in outbox runs or workers).

### Complexity

O(R x C) in recipients and channels, as today.

### Resource bounds

No process, no table, no file. The declaration's persistent term grows by
one list per subject.

### Recursion and re-entry

None; the declaration is read, not written, at notify time.

### Failure and degraded mode

An `available_for?/1` that raises is treated as `false`, so the
notification goes by email and a warning names the channel. A failed
preference read keeps today's `[{:email, nil}]` fallback
(`accounts/notification.ex:143-148`).

### Security and tenancy

n/a: no new data; the preference read stays scoped by tenant and the
platform's unauthorized read already used by `by_default/4`.

### Public interface

Consistent with the set's single way to declare a subject and a channel:

```elixir
notifications do
  subject :shift_due, sender: Reelsberry.Notices.ShiftDue, default: [:in_app, :email]
  subject :weekly_digest, sender: Reelsberry.Notices.Digest, default: true   # = [:email]
  channel :in_app, adapter: Lagrange.Accounts.Notification.InApp
  channel :sms, adapter: Lagrange.Integrations.Channels.Sms
end
```

```elixir
# Lagrange.Product.Declaration
@spec default_channels(atom()) :: [atom()]
@spec available_for?(atom(), Ash.UUID.t()) :: boolean()

# Lagrange.Accounts.Notification.Channel, new optional callback
@callback available_for?(tenant_id :: Ash.UUID.t()) :: boolean()
@optional_callbacks available_for?: 1
```

RESHER declares `default: [:in_app]` for its document subjects and deletes
its seeding; Axonn declares `default: [:in_app, :email]` for `run_failed`.

The product writes: one `default:` value per subject. It gets for free:
defaults for every member present and future, the per-channel override,
the compile check on channel names, and the email fallback. Extension
point: `available_for?/1` on its own adapters.

Compatibility: `default: true | false` reads as before; `default?/1` keeps
its meaning; `declined_email_for` stays.

### Observability

Telemetry `[:lagrange, :notification, :fallback]` with subject, channel
and reason (`:unlinked` or `:unavailable`). A rising count for one channel
is the signal that an organization lacks a provider.

### Second and third step

Next: `connect-an-organization-to-outside-providers` implements
`available_for?/1` for SMS and mail connections. At 10x subjects the
declaration list grows linearly; nothing per notification changes.

### Grounding

`product/dsl.ex:101-137`, `product/declaration.ex:29-95`,
`accounts/notification.ex:64-149`, `notification_preference.ex:135-149` and
`:238`, `telegram.ex:22-23`, `openspec/specs/accounts/spec.md` (FR-011 at
line 231, FR-041 at line 1227).
