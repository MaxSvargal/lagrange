defmodule LagrangeAdminWeb.SubscriptionLive.ChangePlan do
  @moduledoc "Moves the subscription to another paid plan, charging the prorated difference."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :request_plan_change,
    label: "Change plan",
    icon: "hero-arrows-right-left",
    item_argument: :subscription_id

  require Ash.Query

  def extra_fields do
    [
      plan_id: %{
        module: Backpex.Fields.Select,
        label: "New plan",
        type: :string,
        prompt: "Choose a plan",
        options: &plan_options/1
      }
    ]
  end

  defp plan_options(%{current_user: %Lagrange.Operators.Operator{} = operator}) do
    Lagrange.Billing.Plan
    |> Ash.Query.filter(tier != :free)
    |> Ash.Query.sort(key: :asc)
    |> Ash.read!(actor: operator)
    |> Enum.map(&{"#{&1.key} (#{&1.included_tokens} tokens)", &1.id})
  end

  defp plan_options(_assigns), do: []
end

defmodule LagrangeAdminWeb.SubscriptionLive.Cancel do
  @moduledoc "Ends the subscription at its period end."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :request_cancel,
    label: "Cancel subscription",
    icon: "hero-x-circle",
    item_argument: :subscription_id
end

defmodule LagrangeAdminWeb.SubscriptionLive.Credit do
  @moduledoc "Credits the customer from the latest payment, in the currency's minor unit."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :request_credit,
    label: "Credit",
    icon: "hero-banknotes",
    item_argument: :subscription_id

  def extra_fields do
    [
      amount: %{
        module: Backpex.Fields.Number,
        label: "Amount (minor unit, e.g. cents)",
        type: :integer
      }
    ]
  end
end
