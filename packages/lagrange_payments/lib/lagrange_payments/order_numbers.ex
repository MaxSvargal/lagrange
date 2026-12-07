defmodule LagrangePayments.OrderNumbers do
  @moduledoc "Deprecated: `PaymentProviders.OrderNumbers`, kept until 2027-03-01."
  @moduledoc tier: :public

  @doc """
  The key's current number: `:new` when this call took it, or
  `{:existing, taken_at}` with the time it was taken.
  """
  @callback number(key :: String.t()) ::
              {:ok, pos_integer(), :new | {:existing, DateTime.t()}} | {:error, term()}

  @doc """
  Retires the key's current number and takes one no key has held, for a
  number the provider answered with a payment that names something else.
  """
  @callback renumber(key :: String.t()) :: {:ok, pos_integer()} | {:error, term()}
end
