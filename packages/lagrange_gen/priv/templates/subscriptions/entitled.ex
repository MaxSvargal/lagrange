defmodule MyApp.Billing.Entitled do
  @moduledoc "For tests: puts a person's subscriber on the cheapest plan that grants an operation, without a payment."

  alias MyApp.Billing.{Plans, Subscriptions}

  def entitled(who, operation) do
    subscriber = Subscriptions.subscriber(who)

    with true <- is_binary(subscriber),
         false <- Plans.grants?(Subscriptions.plan(subscriber), operation),
         %{} = plan <- Plans.granting(operation) do
      subscribe!(subscriber, plan)
    end

    who
  end

  defp subscribe!(subscriber, plan) do
    {:ok, subscription} = Subscriptions.open(subscriber)
    now = PaymentProviders.Providers.Fake.now()
    ends = PaymentProviders.Period.shift(now, 1, Plans.interval(plan))

    subscription
    |> Ash.Changeset.for_update(:advance, %{
      to: :active,
      plan: plan["name"],
      anchor_at: now,
      current_period_start: now,
      current_period_end: ends,
      due_at: ends
    })
    |> Ash.update!(authorize?: false)
  end
end
