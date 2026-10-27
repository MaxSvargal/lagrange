defmodule LagrangePayments.OrderNumbers do
  @moduledoc """
  Where a provider that keys payments by an integer order number takes it
  (`design/FR-433`): one number per idempotency key, the same one every
  time, never shared with another key and never handed out again once
  retired. Numbers lie in `1..2_147_483_647`.

  A product configures its source as
  `config :lagrange_payments, :order_numbers, Module`.
  """
  @moduledoc tier: :extension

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
