# Effects and webhooks

## Where a reaction runs

Pick the place by when the reaction must commit (`platform/FR-122`):

| The reaction | Commits | Write it as |
|---|---|---|
| A write in the action's own domain | with the action | an Ash change, or an inline `Ash.Signals` listener in that domain |
| A write in another domain | with the action | a `Reactor` or the product's posting engine, never an inline listener |
| A write inside the platform that may follow | after the commit | an `Ash.Signals` listener delivered by `AshOban.Signals`, its action `use Lagrange.Outbox.Listener` |
| A call outside the platform (mail, a provider, storage) | after the commit | a declared effect (`lagrange_resource:effects`) |
| A screen refresh | after the commit | the resource's PubSub topic, folded by a live view (`platform/FR-020`) |

```elixir
signals_in do
  from MyApp.Sales.Signals do
    on :document_posted, :recalculate, delivery: {AshOban.Signals, queue: :effects}
  end
end

action :recalculate do
  argument :signal, MyApp.Sales.Signals.DocumentPosted, allow_nil?: false
  run MyApp.Ledgers.Recalculate
end
```

- `AshOban.Signals` inserts the job in the emitting transaction, so a
  rolled-back action leaves none, and runs the listener after the commit
  with the emitter's tenant and actor (`platform/FR-121`).
- `use Lagrange.Outbox.Listener` and define `listen/3`: it runs the body
  and records a receipt in one transaction, so a job that runs twice takes
  effect once. A listener without it runs again on every retry.
- A listener writes only to the platform's repo. A call outside it is an
  effect.
- `mix lagrange.signals` lists every listener with its emitter, both
  domains and its commit point; `--check` fails on an inline listener in
  another domain than its emitter's, outside
  `ops/baselines/signal_listeners.tsv`.
- Only a live view or live component subscribes to a resource's PubSub
  topic. PubSub drops messages on a restart, so a background module that
  writes on each message loses work. `mix pubsub.check` reports one,
  outside `ops/baselines/pubsub_check.tsv` (`platform/FR-120`); name a
  product's own subscribe helpers under `config :lagrange_resource,
  pubsub_check: [helpers: [{MyApp.Feed, :follow}]]`.
- `Ash.Signals` is Ash's signal between resources. It is not
  `Lagrange.Engine.Flow.Signals`, which sends a named signal to a waiting
  flow run.

## The platform is the effects outbox

```elixir
config :lagrange_resource, effects_outbox: Lagrange.Outbox
```

- Declare a side effect on the resource (`lagrange_resource:effects`).
  `Lagrange.Outbox` records it in the action's transaction and its
  worker runs it on the `:effects` queue after the commit.
- A failed run is retried up to its `retry:` count and then stays for an
  operator: `Lagrange.Outbox.retry_run/2` or `Lagrange.Outbox.discard_run/2`.
  Never delete a run.
- Ask whether an effect ran with
  `Lagrange.Outbox.recorded?(effect, key, tenant_id)`. Pass the tenant for
  an effect recorded per tenant: a `nil` tenant raises for such an effect,
  so a check never reads another tenant's row (platform/FR-140).
- List the external calls the check must find under
  `config :lagrange_resource, effects_check: [external: [...]]`.

## Outbound webhooks

```elixir
{:ok, _deliveries} =
  Lagrange.Webhooks.publish(tenant_id, "report.ready", %{"project_id" => project_id})
```

- Publish inside the transaction of the change that caused the event, so
  the event exists exactly when the change does.
- An event type must be in a catalogue:
  `config :lagrange_kernel, Lagrange.Webhooks, catalogues: [MyApp.WebhookEvents]`, where
  `MyApp.WebhookEvents.event_types/0` returns the type strings.
- `data` is a JSON map. Never put a secret or a person's private content
  in it.
- A tenant registers its endpoints with `Lagrange.Webhooks.register_endpoint/4`;
  an endpoint URL is checked with `Lagrange.Http.Destination` before any
  delivery.
- The signing secret is shown once: read it from the result's
  `__metadata__.secret` of `register_endpoint` and `rotate_endpoint_secret`
  and show it to the person then. A later read never returns it.

## Inbound webhooks

```elixir
defmodule MyApp.Inbound.Acme do
  @behaviour Lagrange.Webhooks.Inbound

  @impl true
  def verify(raw_body, headers, secret), do: MyApp.Acme.verify(raw_body, headers, secret)

  @impl true
  def normalize(payload), do: Map.take(payload, ["id", "type", "data"])

  @impl true
  def idempotency_key(payload), do: payload["id"]

  @impl true
  def handle(event), do: MyApp.Acme.apply_event(event)
end
```

- Declare the source in the product's `inbound` section, and add its
  secret under `config :lagrange_kernel, Lagrange.Webhooks.Inbound, sources:
  %{"acme" => [module: MyApp.Inbound.Acme, secret: secret]}`.
- `verify/3` sees the raw body. Never parse before verifying.
- `idempotency_key/1` must be the provider's event id, so a redelivery is
  stored once and handled once.
- `handle/1` runs after the commit, from the outbox. Make it safe to run
  twice.
- Implement `available?/0` to answer 404 while the source is switched off.
