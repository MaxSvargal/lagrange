defmodule MyApp.Billing.Checks.Subscriber do
  @moduledoc "The actor belongs to the row's subscriber, so one subscriber never reads another's billing."

  use Ash.Policy.FilterCheck

  import Ash.Expr

  @impl true
  def describe(_opts), do: "the actor belongs to the subscriber"

  @impl true
  def filter(actor, _authorizer, _opts),
    do: expr(subscriber_id in ^MyApp.Billing.Subscriptions.subscribers(actor))
end
