## Why

A subject declared `default: true` is on before a person answers, but only
on email (`packages/lagrange_kernel/lib/lagrange/accounts/notification.ex:121-149`:
`Map.get(answers, :email, Declaration.default?(subject))`). A product that
wants a subject in the in-app inbox by default, or on email and in-app, has
no way to say so; RESHER seeds preference rows at sign-up to get it, and the
rows miss members who join later and subjects added later. A channel can
also be ready in the release yet unusable for one organization (an
organization with no connected SMS provider); today only a release-wide
`available?/0` exists (`product/declaration.ex:162-165`).

## What Changes

- **`default:` names channels.** `subject :x, sender: M, default: [:in_app,
  :email]`. `default: true` keeps meaning `[:email]` and `default: false`
  means `[]`, so existing declarations read the same.
- **Read-time defaults.** A person who has no answer for a subject on a
  channel gets the subject's default for that channel. No preference rows
  are written on their behalf.
- **Unavailable for one organization falls back to email.** A channel
  adapter may answer `available_for?(tenant_id)`; a default or chosen
  channel that answers `false` goes to email, the way an unlinked messenger
  channel does today (`accounts/FR-043`).
- **One public interface** for the declaration and the adapter callback.

## Non-Goals

- An organization-level default set by an administrator.
- Changing what a person's own answer means: an answer always wins.
- Settings screens.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: adds `accounts/FR-092` to `accounts/FR-094`; narrows
  `accounts/FR-011` per its accepted SCR-001 (absence means the declared
  default, and silence without one).

## Impact

- `lagrange_kernel`: `Lagrange.Product.Dsl` (`default:` type),
  `Lagrange.Product.Subject`, `Lagrange.Product.Declaration`
  (`default_channels/1`, `available_for?/2`), `Notification.recipients/4` and
  `channels/4`, `Lagrange.Accounts.NotificationPreference` (one read action
  `declined_on`), the optional channel callback, usage rules.
- Existing declarations with a boolean `default:` are unchanged.

## Consumers

- RESHER: `lib/resher/messaging/notification.ex` and its preference seeding
  in change 177 run this today.
- Reelsberry: its shift reminders want in-app and email on by default for
  every new member, which seeding at sign-up misses.

Cost: one DSL type change, two declaration functions, one read action, about
180 lines with tests.
Escape hatch: keep `default: true` or `false`; behaviour is today's.
