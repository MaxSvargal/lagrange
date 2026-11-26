## Why

The kernel delivers notifications by email and Telegram only
(`packages/lagrange_kernel/lib/lagrange/accounts/notification/channel.ex:67-108`).
A product that wants a bell with unread notifications inside its own pages
builds the inbox, the read marks, the live counter and the "may this person
see the thing" check itself. RESHER wrote all four in its change 177, and
the next product would write them again. The owner's rule puts generic
capability in Lagrange, so the inbox moves here.

## What Changes

- **An inbox.** A kernel resource keeps each in-app notification for one
  person in one organization: subject, what it is about, rendered title and
  body, an optional action, a case key and a read mark. A repeat of the same
  case updates the entry and makes it unread again instead of adding a row.
- **Reading it.** The person lists their inbox a page at a time, marks one or
  all read and reads an unread count. Nobody reads another person's inbox.
- **An `:in_app` channel.** A kernel adapter on the existing channel port,
  declared like any channel: `channel :in_app, adapter:
  Lagrange.Accounts.Notification.InApp`. It needs no linked address.
- **Live updates.** After the entry commits, the person's open pages hear of
  it and of the new unread count on one PubSub topic.
- **A sender behaviour with a readability hook.** A subject's sender may
  render one notification for every channel (`render/2`) instead of building
  mail by hand, and may answer which recipients can read the subject
  (`readers/3`). Recipients who cannot are told on no channel.
- **One kernel effect to notify.** `Lagrange.Accounts.Notification.Notify`
  runs from a resource's `effects` section, so a product notifies by
  declaration instead of writing a worker.

## Non-Goals

- Screens. The bell, the inbox page and its settings row are the product's
  or a later web-kit change; this change gives them a read, two actions and a
  topic.
- Push to a mobile device; a product declares such a channel with its own
  adapter.
- Per-subject default channels; that is `declare-default-channels-per-subject`.
- Digests, snoozing, or deleting entries by the person.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: adds `accounts/FR-087` to `accounts/FR-091`: the inbox, its
  reads and marks, its live topic, the readability hook and the public
  interface.

## Impact

- `lagrange_kernel`: `Lagrange.Accounts.Notification.InApp` (adapter),
  `Lagrange.Accounts.InboxEntry` (resource and migration),
  `Lagrange.Accounts.Notification.Sender` (behaviour),
  `Lagrange.Accounts.Notification.Notify` (effect), changes to
  `Notification.channels/4` and `Channel.deliver/3` for an addressless
  channel, code interfaces on `Lagrange.Accounts`, usage rules.
- No change to existing senders: `deliver/2` senders keep working.

## Consumers

- RESHER: `lib/resher/messaging/notification.ex`,
  `lib/resher/messaging/channels/in_app.ex`,
  `lib/resher/messaging/recipients.ex` and
  `lib/resher_web/live/messaging/shell_hook.ex` (change 177) run this today.
- Axonn: the studio's checkpoint and run notifications reach only email and
  Telegram; it declares `:in_app` to show them inside the studio.

Cost: one resource, one adapter, one behaviour, one effect module, about
450 lines with tests.
Escape hatch: do not declare `:in_app`; a product may declare its own
adapter under any channel name on the same port.
