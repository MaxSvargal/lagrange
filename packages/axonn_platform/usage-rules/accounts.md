# Accounts, notifications and operators

## Users and members

- Reach people through `Axonn.Accounts`' code interface: `invite/3`,
  `accept_invitation/2`, `grant_membership/3`, `withdraw_membership/2`,
  `memberships_in/2`, `organization_roster/2` and the rest.
- A withdrawal is broadcast on `Axonn.Accounts.topic/1` for the user. A
  session that keeps a membership in memory subscribes to it.
- Identity mail needs `config :axonn_platform, :identity_base_url` and
  `config :axonn_platform, :identity_from`; the token secret is
  `config :axonn_platform, :token_signing_secret`. Set all three in
  `config/runtime.exs` from the environment.

## Notifications go to the people who asked

```elixir
recipients =
  Axonn.Accounts.Notification.recipients(tenant_id, :report_ready, project_id)

for user <- recipients do
  MyApp.Senders.ReportReady.deliver(user, %{project_ref: project_id})
end
```

- A subject must be declared in the product's `notifications` section.
  An undeclared subject has no recipients and is logged once.
- Resolve recipients when sending, not when enqueuing: a person who turned
  the subject off in between is not mailed.
- Every notification leaves through
  `Axonn.Accounts.Notification.Channel.deliver/2`, which always returns
  `:ok` and logs a failed delivery. Never call `Axonn.Mailer` from a
  sender.
- A mail names what happened and links to it. It never carries tenant
  content, transcripts or agent output.

## Operators are not users

- `Axonn.Operators.Operator` is platform staff, with its own sign-in and
  token store. Never give an `Axonn.Accounts.User` operator powers, and
  never look an operator up as a user.
- An admin call passes `Axonn.Operators.scope(operator)` as its options.
  A screen acting on a customer's record replaces the tenant and passes the
  operator's typed reason as `context.operator_reason`.
- Operator access to tenant rows comes from the resource's
  `operator_access` section (`axonn_resource:operator_access`), not from a
  bypass written in a policy.
