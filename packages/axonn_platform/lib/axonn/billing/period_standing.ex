defmodule Axonn.Billing.PeriodStanding do
  @moduledoc """
  Where a tenant stands in its billing period (`metering/FR-036`): the
  credits used against its allowance, when the period renews, and whether it
  is at its hard limit. Only an unpaid plan has one; a paid plan past its
  allowance is billed for the overage and keeps working.
  """

  alias Axonn.Billing
  alias Axonn.Metering
  alias Axonn.Tenancy.Plans

  defstruct [:plan, :used_credits, :included_credits, :renews_at, hard_limit?: false]

  @type t :: %__MODULE__{
          plan: atom() | nil,
          used_credits: non_neg_integer(),
          included_credits: non_neg_integer() | nil,
          renews_at: DateTime.t(),
          hard_limit?: boolean()
        }

  # The free allowance when no billing plan row is seeded.
  @free_credits 100

  @spec of(Ash.UUID.t()) :: {:ok, t()} | {:error, term()}
  def of(tenant_id) do
    with {:ok, tenant} <- Axonn.Tenancy.get_tenant(tenant_id, authorize?: false) do
      plan = Plans.cast(Map.get(tenant, :plan_override) || Map.get(tenant, :plan))
      subscription = if Billing.enabled?(), do: Billing.current_subscription(tenant_id)
      {from, to} = Map.fetch!(Billing.current_periods([tenant_id]), tenant_id)
      per_credit = Plans.tokens_per_credit()
      included = included_credits(tenant, subscription, plan, per_credit)
      used = used_credits(tenant_id, from, to, per_credit)

      {:ok,
       %__MODULE__{
         plan: plan,
         used_credits: used,
         included_credits: included,
         renews_at: to,
         hard_limit?: not Plans.paid?(plan) and is_integer(included) and used >= included
       }}
    end
  end

  defp included_credits(tenant, subscription, plan, per_credit) do
    case Billing.included_tokens(tenant, subscription) do
      tokens when is_integer(tokens) -> div(tokens, per_credit)
      nil -> if Plans.paid?(plan), do: nil, else: @free_credits
    end
  end

  defp used_credits(tenant_id, from, to, per_credit) do
    case Metering.period_totals(to_string(tenant_id), from, to, authorize?: false) do
      {:ok, totals} -> Metering.credits(totals, per_credit).used
      {:error, _unreadable} -> 0
    end
  end
end
