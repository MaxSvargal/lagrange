# Operator access

`Lagrange.Resource.OperatorAccess` lets a platform admin and an enabled
operator read every tenant's rows. It is a separate extension: adopt it
per resource, only where operators need the rows.

```elixir
use Ash.Resource,
  domain: MyApp.Catalog,
  authorizers: [Ash.Policy.Authorizer],
  extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

operator_access do
  sensitive_actions [:suspend, :offboard]
end
```

- The extension prepends two bypasses to the `policies` block:
  `actor_attribute_equals(:platform_admin?, true)` and the configured
  `operator_check`. Write only the resource's own policies.
- Never write those bypasses by hand, and never add them through a
  fragment: a fragment's policies land after the resource's own, where a
  bypass short-circuits nothing.
- `Lagrange.Resource` itself injects nothing. A platform catalog or hosting
  record that must not gain an operator bypass does not adopt this
  extension.
- `sensitive_actions` puts a `forbid_unless` on the configured
  `step_up_check` ahead of the bypass: an operator must have passed a
  second factor recently to run them.
- `Lagrange.Resource.operator?/1` answers whether an actor is the configured
  operator struct; `Lagrange.Resource.operator_access/1` reads one key of the
  configuration.

## Changes, validations and checks

Each delegates, when it runs, to the module named in
`config :lagrange_resource, :operator_access`:

| Use | Delegates to |
|---|---|
| `change Lagrange.Resource.Changes.Audit` | `audit_change` |
| `validate {Lagrange.Resource.Validations.HouseWorkOnly, field: :tenant_id}` | `house_work_validation` |
| `authorize_if Lagrange.Resource.Checks.ActorIsOperator` | `operator_check` |
| `forbid_unless Lagrange.Resource.Checks.RecentSecondFactor` | `step_up_check` |

`HouseWorkOnly` admits an operator's work in its house tenant only;
`field:` names the tenant attribute and is required.
