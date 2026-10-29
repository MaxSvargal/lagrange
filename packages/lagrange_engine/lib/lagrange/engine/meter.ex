defmodule Lagrange.Engine.Meter do
  @moduledoc """
  May a run spend, and the record that it did (`engine/FR-442`): a run's
  spend, its tenant's standing in the period, the budget lifts recorded
  against it, the plans a profile layer may name, and what a credit is worth.

  `config :lagrange_engine, Lagrange.Engine, meter:` names the implementation;
  `resources: [consumption: ..., consumption_table: ...]` names the
  consumption resource the engine's figures read (`Lagrange.Engine.HostConsumption`
  unless set) and its table (`"consumption_records"` unless set), at compile time.
  """
  @moduledoc tier: :extension

  @type standing :: %{required(:hard_limit?) => boolean(), optional(atom()) => term()}
  @type lift :: %{required(:amount_usd) => Decimal.t(), optional(atom()) => term()}

  @callback run_spend(run :: map()) :: {:ok, Decimal.t()} | {:error, term()}
  @callback period_standing(tenant_id :: term()) :: {:ok, standing()} | {:error, term()}
  @callback spend_authorizations!(filter :: keyword()) :: [lift()]
  @callback record_spend_authorization(attrs :: map()) :: {:ok, lift()} | {:error, term()}
  @callback plan(name :: term()) :: atom() | nil
  @callback plans() :: [atom()]
  @callback paid_plan?(plan :: term()) :: boolean()
  @callback token_units() :: [atom()]
  @callback usd_per_credit() :: Decimal.t()

  @resources Application.compile_env(:lagrange_engine, [Lagrange.Engine, :resources], [])

  @doc "The consumption resource the figures read."
  @spec consumption() :: module()
  def consumption, do: Keyword.get(@resources, :consumption, Lagrange.Engine.HostConsumption)

  @doc false
  @spec consumption_table() :: String.t()
  def consumption_table, do: Keyword.get(@resources, :consumption_table, "consumption_records")

  def run_spend(run), do: call(:run_spend, [run])
  def period_standing(tenant_id), do: call(:period_standing, [tenant_id])
  def spend_authorizations!(filter), do: call(:spend_authorizations!, [filter])
  def record_spend_authorization(attrs), do: call(:record_spend_authorization, [attrs])

  @doc "The plan `name` names, or `nil`."
  def plan(name), do: call(:plan, [name])
  def plans, do: call(:plans, [])
  def paid_plan?(plan), do: call(:paid_plan?, [plan])
  def token_units, do: call(:token_units, [])

  @doc "What one credit, the unit a person buys, is worth in US dollars."
  def usd_per_credit, do: call(:usd_per_credit, [])

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:meter, callback, args)
end
