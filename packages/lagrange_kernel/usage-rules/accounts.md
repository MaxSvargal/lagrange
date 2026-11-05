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
  them manage sessions.
- The product's authority sets the idle limit with `idle_after/1`, a
  `Duration` or `:never` (the default).
- `LagrangeWeb.Shell.Hooks` and `LagrangeWeb.Plugs.BindOrganization` count
  the person's requests. A route or live view outside them calls
  `Lagrange.Accounts.BoundSessions.seen/4` on each request the person
  sends, never on a heartbeat.
- An ended session is told on `[:lagrange, :accounts, :binding, :ended]`
  with its reason (`Lagrange.Accounts.Telemetry`).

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
