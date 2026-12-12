# Accounts, notifications and operators

## Users and members

- Reach people through `Lagrange.Accounts`' code interface: `invite/3`,
  `accept_invitation/2`, `grant_membership/3`, `withdraw_membership/2`,
  `memberships_in/2`, `organization_roster/2` and the rest.
- A withdrawal is broadcast on `Lagrange.Accounts.topic/1` for the user. A
  session that keeps a membership in memory subscribes to it.
- Identity mail needs `config :lagrange_kernel, :identity_base_url` and
  `config :lagrange_kernel, :identity_from`; the token secret is
  `config :lagrange_kernel, :token_signing_secret`. Set all three in
  `config/runtime.exs` from the environment.

## Sessions bound to an organization

- A member lists the organization's live sessions with
  `Lagrange.Accounts.bound_sessions(scope: scope)` and ends one with
  `Lagrange.Accounts.end_bound_session(id, scope: scope)`. They see and end
  their own; every member's only when the product's access model lets
  them manage sessions. The list leaves out sessions past the idle limit,
  and each row carries the `client_address` and `user_agent` it bound from.
- The product's authority sets the idle limit with `idle_after/1`, a
  `Duration` or `:never` (the default).
- When a rule the authority answers on changes, the product calls
  `Lagrange.Accounts.BoundSessions.end_refused(tenant_id)` once: it ends
  every live session the authority now refuses and leaves a held password
  change open.
- `LagrangeWeb.Hooks` and `LagrangeWeb.Plugs.BindOrganization` count
  the person's requests. A route or live view outside them calls
  `Lagrange.Accounts.BoundSessions.seen/4` on each request the person
  sends, never on a heartbeat.
- An ended session is told on `[:lagrange, :accounts, :binding, :ended]`
  with its reason (`Lagrange.Accounts.Telemetry`), and a start on
  `[:binding, :established]`; both carry the row id as `session_id`, so a
  journal pairs them.

## Notifications go to the people who asked

```elixir
recipients =
  Lagrange.Accounts.Notification.recipients(tenant_id, :report_ready, project_id)

for user <- recipients do
  MyApp.Senders.ReportReady.deliver(user, %{project_ref: project_id})
end
```

- A subject must be declared in the product's `notifications` section.
  An undeclared subject has no recipients and is logged once.
- Resolve recipients when sending, not when enqueuing: a person who turned
  the subject off in between is not mailed.
- Every notification leaves through
  `Lagrange.Accounts.Notification.Channel.deliver/2`, which always returns
  `:ok` and logs a failed delivery. Never call `Lagrange.Mailer` from a
  sender.
- A mail names what happened and links to it. It never carries tenant
  content, transcripts or agent output.

## Sending mail through the host's relay

- `config :lagrange_kernel, Lagrange.Mailer, adapter: Lagrange.Mailer.Relay`
  sends through the host's own Postfix relay with a login (`accounts/FR-085`).
  Its settings come from `LAGRANGE_MAIL_RELAY_HOST` (`127.0.0.1`),
  `LAGRANGE_MAIL_RELAY_PORT` (587), `LAGRANGE_MAIL_RELAY_USERNAME` and
  `LAGRANGE_MAIL_RELAY_PASSWORD`, which the host's `mail` role writes into
  the release environment.
- A production boot with the relay and no password stops naming
  `LAGRANGE_MAIL_RELAY_PASSWORD`; development warns.
- A 5xx reply is `{:refused, code, text}` and is not retried; a 4xx reply, a
  refused connection or a timeout is `{:unreachable, reason}` and the outbox
  retries it. No reason holds the password or its base64 forms.

## Default channels

- A person's answer for a subject on a channel decides that channel, on or
  off. With no answer there, the subject's declared default decides
  (`accounts/FR-092`). The default is read when notifying; nothing is
  written for the person, so a member who joins later gets it too.
- A member is a recipient by default unless they turned the subject off on
  every one of its default channels.
- A channel adapter may answer `available_for?(tenant_id)`
  (`accounts/FR-093`). When it answers `false`, or raises, a notification on
  that channel goes by email once instead, as an unlinked messenger does,
  and `[:lagrange, :notification, :fallback]` reports the subject, the
  channel and the reason (`:unavailable` or `:unlinked`). It is called once
  per recipient and channel, so it reads a cached or indexed value. An
  adapter without it delivers for every organization; `available?/0` still
  decides for the whole release.

## In-app inbox

A product that wants notifications in the app declares the channel, writes
one sender with `render/2`, and names the effect on the action that should
notify:

```elixir
notifications do
  subject :report_failed, sender: MyApp.Senders.ReportFailed
  channel :in_app, adapter: Lagrange.Accounts.Notification.InApp
end

defmodule MyApp.Senders.ReportFailed do
  @behaviour Lagrange.Accounts.Notification.Sender
  use Gettext, backend: MyApp.Gettext

  @impl true
  def render(_user, %{name: name}) do
    %{
      title: gettext("Report %{name} failed", name: name),
      action: %{label: gettext("Open"), path: "/reports"},
      case: "report:#{name}"
    }
  end

  # Optional: who of the recipients may read the report.
  @impl true
  def readers(users, tenant_id, report_id), do: MyApp.Reports.readers(users, tenant_id, report_id)
end

# On the resource, with the `Lagrange.Resource.Effects` extension:
effects do
  effect :notify_report_failed,
    on: [:fail],
    run: Lagrange.Accounts.Notification.Notify,
    payload: &%{subject: :report_failed, subject_ref: &1.id, name: &1.name}
end
```

- The product writes the subject, the sender and the effect line. The
  platform picks the recipients (`recipients/4`), asks `readers/3` once,
  renders in each person's language, and delivers on every channel they
  turned on: mail, a messenger, and the inbox (`accounts/FR-090`,
  `accounts/FR-091`).
- `Notify` runs from the outbox after the action commits: a rolled-back
  action notifies nobody. Payload keys other than `subject` and
  `subject_ref` reach `render/2` as facts, keyed by atom.
- `render/2` returns `:title` and optionally `:body`, `:action` (a label
  and a path), `:case` and `:mail`. A `:case` keeps one entry per person,
  subject and case, marked unread again on each notification; without it
  each notification adds an entry. Without `:mail` the platform draws one
  from the title and body.
- `readers/3` returns `{:ok, users}`; the rest are told on no channel. An
  error or a raise tells nobody and logs the subject.
- A person reads their inbox through `Lagrange.Accounts.inbox`,
  `unread_count`, `mark_read` and `mark_all_read`, as the actor in the
  bound organization; only their own entries there are reachable
  (`accounts/FR-088`).
- A live view follows the inbox with
  `Lagrange.Accounts.InboxEntry.subscribe(tenant_id, user_id)` in its
  connected mount. After each committed write it receives
  `{:inbox, %{unread: count}}`, with `:entry` when one was kept. Subscribe
  only from a live view; `mix pubsub.check` flags other callers.
- Read entries are pruned after `config :lagrange_kernel, Lagrange.Accounts,
  notification_inbox_retention_days:`, 180 by default. Unread entries stay.
- Extension points: `Lagrange.Accounts.Notification.Sender` (`render/2`,
  `readers/3`), `Lagrange.Accounts.Notification.Channel` (`address/1` for a
  channel that needs no linked chat), and `Notify` as an effect target.
  A sender with only `deliver/2` keeps working as before.

## Operators are not users

- `Lagrange.Operators.Operator` is platform staff, with its own sign-in and
  token store. Never give an `Lagrange.Accounts.User` operator powers, and
  never look an operator up as a user.
- An admin call passes `Lagrange.Operators.scope(operator)` as its options.
  A screen acting on a customer's record replaces the tenant and passes the
  operator's typed reason as `context.operator_reason`.
- Operator access to tenant rows comes from the resource's
  `operator_access` section (`lagrange_resource:operator_access`), not from a
  bypass written in a policy.
