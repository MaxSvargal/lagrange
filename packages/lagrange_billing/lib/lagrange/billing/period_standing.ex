defmodule Lagrange.Billing.PeriodStanding do
  @moduledoc """
  Where a tenant stands in its billing period (`metering/FR-036`): the
  credits used against its allowance, the credits left in its unexpired
  grants, when the period renews, and whether it is at its hard limit. Only
  a plan that bills no overage has one, reached once the allowance and the
  grants are spent; a subscription whose plan prices overage in its currency
  is billed for it and keeps working. Reading it settles the period's consumption past the allowance
  against the grants (`billing/FR-023`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Billing
  alias Lagrange.Billing.{CreditPacks, CreditReservations}
  alias Lagrange.Billing.Plan
  alias Lagrange.Metering
  alias Lagrange.Tenancy.Plans

  defstruct [
    :plan,
    :used_credits,
    :included_credits,
    :renews_at,
    :credits_left,
    :allowance_left,
    grant_credits: 0,
    held_credits: 0,
    hard_limit?: false
  ]

  @type t :: %__MODULE__{
          plan: atom() | nil,
          used_credits: non_neg_integer(),
          included_credits: non_neg_integer() | nil,
          grant_credits: non_neg_integer(),
          held_credits: non_neg_integer(),
          credits_left: non_neg_integer() | nil,
          allowance_left: non_neg_integer() | nil,
          renews_at: DateTime.t(),
          hard_limit?: boolean()
        }

  @free_credits 100

  @doc """
  The standing of a tenant, given as its id or as the loaded tenant (which
  is read no more). `opts`: `force: true` settles the draw even with no
  grant; `now`.
  """
  @spec of(Ash.UUID.t() | struct(), keyword()) :: {:ok, t()} | {:error, term()}
  def of(tenant_or_id, opts \\ []) do
    with {:ok, tenant} <- loaded(tenant_or_id) do
      tenant_id = tenant.id
      plan = Plans.cast(Map.get(tenant, :plan_override) || Map.get(tenant, :plan))
      subscription = if Billing.enabled?(), do: Billing.current_subscription(tenant_id)
      {from, to} = Map.fetch!(Billing.current_periods([tenant_id]), tenant_id)
      per_credit = Plans.tokens_per_credit()
      included = included_credits(tenant, subscription, plan, per_credit)
      reserved = CreditReservations.figures(tenant_id, from, to)
      used = used_credits(tenant_id, from, to, per_credit, opts) + reserved.settled_allowance
      spent = used + reserved.held_allowance
      past = if is_integer(included), do: max(spent - included, 0), else: 0
      grants = settle(tenant_id, from, past, opts)
      allowance_left = if is_integer(included), do: max(included - spent, 0)

      {:ok,
       %__MODULE__{
         plan: plan,
         used_credits: used,
         included_credits: included,
         grant_credits: grants,
         held_credits: reserved.held_allowance + reserved.held_grants,
         allowance_left: allowance_left,
         credits_left: allowance_left && allowance_left + grants,
         renews_at: to,
         hard_limit?:
           not bills_overage?(subscription) and is_integer(included) and spent >= included and
             grants == 0
       }}
    end
  end

  defp loaded(%{__struct__: _} = tenant), do: {:ok, tenant}
  defp loaded(tenant_id), do: Lagrange.Tenancy.get_tenant(tenant_id, authorize?: false)

  defp bills_overage?(%{plan: %Plan{} = plan, currency: currency}),
    do: (Plan.overage_price(plan, currency) || 0) > 0

  defp bills_overage?(_no_subscription), do: false

  defp included_credits(tenant, subscription, plan, per_credit) do
    case Billing.included_tokens(tenant, subscription) do
      tokens when is_integer(tokens) -> div(tokens, per_credit)
      nil -> unlisted_credits(tenant, subscription, plan)
    end
  end

  defp unlisted_credits(tenant, subscription, plan) do
    cond do
      not Plans.paid?(plan) -> @free_credits
      Billing.plan_listed?(tenant, subscription) -> nil
      true -> 0
    end
  end

  defp settle(tenant_id, from, past, opts) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    grants = CreditPacks.spendable(tenant_id, now)

    case CreditPacks.draw(tenant_id, from, past, Keyword.merge(opts, now: now, grants: grants)) do
      {:ok, left} ->
        left

      {:error, reason} ->
        Logger.warning("billing: credits of #{tenant_id} not drawn: #{inspect(reason)}")
        Enum.sum_by(grants, & &1.credits_left)
    end
  end

  defp used_credits(tenant_id, from, to, per_credit, opts) do
    case Metering.standing_totals(to_string(tenant_id), from, to, Keyword.take(opts, [:now])) do
      {:ok, totals} -> Metering.credits(totals, per_credit).used
      {:error, _unreadable} -> 0
    end
  end
end
