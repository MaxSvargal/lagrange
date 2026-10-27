# Verification declarations

`Lagrange.Resource.Verification` records, per action, what it may answer,
what must hold after it, and why it has no examples.

```elixir
use Ash.Resource,
  extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

verification do
  outcomes :withdraw, [:ok, {:invalid, :amount}]
  ensures :withdraw, {MyApp.Ledger.Checks, :balance_dropped?}
  untested :refund, "exercised only through the billing provider's sandbox"
end
```

- `outcomes` lists the results an action may give: `:ok`,
  `{:invalid, field}` and the like.
- `ensures` names a `{module, function}` postcondition. It is called as
  `fun(result, changeset)` after a create, update or destroy, and as
  `fun(result, query_or_input)` after a read or generic action, and
  answers a boolean.
- `untested` says, in words a reviewer can check, why an action has no
  examples. An action has `outcomes` or `untested`, never both.
- The build fails on an unknown action, an `ensures` that is not
  `{module, :function}`, or `outcomes` with `untested` on one action.

## At run time

`Lagrange.Verification.Runtime` checks each `ensures` after the action:

- `mode: :record` (the default) never stops the action. A failed
  postcondition emits `[:lagrange, :verification, :violated]` telemetry and
  goes to the configured recorder, an `Lagrange.Verification.Recorder`
  (`Lagrange.Verification.Recorder.Noop` when none is set).
- `mode: :assert` raises `Lagrange.Verification.Violated`. Set it in test:

```elixir
config :lagrange_resource, Lagrange.Verification.Runtime, mode: :assert
```

- Keep a postcondition cheap and free of side effects: it runs after
  every call of the action.
