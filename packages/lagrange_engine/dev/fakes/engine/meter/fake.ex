defmodule Lagrange.Engine.Meter.Fake do
  @moduledoc """
  `Lagrange.Engine.Meter` without a platform, for tests and a credential-less
  dev (`engine/FR-442`). A run's spend is its `spent_usd`; `put_standing/2`
  sets a tenant's standing (none set: within its limit); lifts are kept in a
  public ETS table.
  """
  @behaviour Lagrange.Engine.Meter

  @table __MODULE__
  @plans [:free, :pro, :team]

  @doc "Sets where `tenant_id` stands in its period."
  def put_standing(tenant_id, standing) do
    :ets.insert(table(), {{:standing, tenant_id}, standing})
    :ok
  end

  @impl true
  def run_spend(run), do: {:ok, Map.get(run, :spent_usd) || Decimal.new(0)}

  @impl true
  def period_standing(tenant_id) do
    case :ets.lookup(table(), {:standing, tenant_id}) do
      [{_key, standing}] -> {:ok, standing}
      [] -> {:ok, %{hard_limit?: false}}
    end
  end

  @impl true
  def spend_authorizations!(filter) do
    filter = Keyword.take(filter, [:tenant_ref, :run_ref])

    for {{:lift, _at}, lift} <- :ets.tab2list(table()),
        Enum.all?(filter, fn {key, value} -> to_string(Map.get(lift, key)) == value end),
        do: lift
  end

  @impl true
  def record_spend_authorization(attrs) do
    lift = Map.update!(attrs, :amount_usd, &Decimal.new/1)
    :ets.insert(table(), {{:lift, System.unique_integer([:monotonic])}, lift})
    {:ok, lift}
  end

  @impl true
  def plan(plan) when plan in @plans, do: plan
  def plan(name) when is_binary(name), do: Enum.find(@plans, &(Atom.to_string(&1) == name))
  def plan(_other), do: nil

  @impl true
  def plans, do: @plans

  @impl true
  def paid_plan?(plan), do: plan(plan) not in [nil, :free]

  @impl true
  def token_units, do: [:input_tokens, :output_tokens]

  @impl true
  def usd_per_credit, do: Decimal.new("0.01")

  defp table do
    case :ets.whereis(@table) do
      :undefined ->
        try do
          :ets.new(@table, [
            :named_table,
            :public,
            :ordered_set,
            {:heir, Process.whereis(:init), nil}
          ])
        rescue
          ArgumentError -> @table
        end

      _tid ->
        @table
    end
  end
end
