defmodule Lagrange.Metering.Denomination do
  @moduledoc """
  The unit consumption is expressed in: USD, as a `:decimal`, closed at a
  single member.

  The cost path produces only USD (the delegated CLI reports
  `total_cost_usd`). A second denomination would need a conversion rate,
  rate source and rate-as-of timestamp per row. `currency` labels every
  `ConsumptionRecord.amount`, which an invoice sums, so it stays constrained.

  Defaulting `nil` to USD loses nothing, since the set has one member;
  leaving it `nil` would make a mismatch undetectable downstream.
  """
  @moduledoc tier: :internal

  @supported ["USD"]
  @default "USD"

  @doc """
  Every denomination the platform supports. Closed at one member; see the
  moduledoc for what a second needs.
  """
  @spec supported() :: [String.t()]
  def supported, do: @supported

  @doc "The denomination used when none is supplied."
  @spec default() :: String.t()
  def default, do: @default

  @doc """
  Whether `currency` is one the platform can honour.

  `nil` answers false: writes default it explicitly, so reads must be able
  to spot a row that escaped that.
  """
  @spec supported?(term()) :: boolean()
  def supported?(currency) when is_binary(currency), do: currency in @supported
  def supported?(_currency), do: false
end
