defmodule OrderCore.State do
  @moduledoc """
  An order's states, as a function over one table:

  | From | Event | To |
  |---|---|---|
  | (new) | `:place` | `:placed` |
  | `:placed` | `:pay` | `:awaiting_payment` |
  | `:placed` | `:on_receipt` | `:confirmed` |
  | `:awaiting_payment` | `:paid` | `:paid` |
  | `:awaiting_payment` | `:deposit_paid` | `:deposit_paid` |
  | `:paid`, `:deposit_paid`, `:confirmed` | `:fulfil` | `:fulfilled` |
  | `:placed`, `:awaiting_payment` | `:timeout`, `:cancel` | `:released` |
  | `:confirmed` | `:cancel` | `:released` |
  | `:released` | `{:late_paid, true, to}` | `to` (`:paid` or `:deposit_paid`) |
  | `:released` | `{:late_paid, false, _}` | `:released` |
  | `:paid`, `:deposit_paid`, `:fulfilled` | `:refund` | `:refunded` |
  """

  @type state ::
          :placed
          | :awaiting_payment
          | :confirmed
          | :paid
          | :deposit_paid
          | :fulfilled
          | :released
          | :refunded

  @spec next(state() | nil, term()) :: {:ok, state()} | {:error, {:invalid, term(), term()}}
  def next(nil, :place), do: {:ok, :placed}
  def next(:placed, :pay), do: {:ok, :awaiting_payment}
  def next(:placed, :on_receipt), do: {:ok, :confirmed}
  def next(:awaiting_payment, :paid), do: {:ok, :paid}
  def next(:awaiting_payment, :deposit_paid), do: {:ok, :deposit_paid}
  def next(state, :fulfil) when state in [:paid, :deposit_paid, :confirmed], do: {:ok, :fulfilled}

  def next(state, event)
      when state in [:placed, :awaiting_payment] and event in [:timeout, :cancel],
      do: {:ok, :released}

  def next(:confirmed, :cancel), do: {:ok, :released}

  def next(:released, {:late_paid, true, to}) when to in [:paid, :deposit_paid], do: {:ok, to}
  def next(:released, {:late_paid, false, _to}), do: {:ok, :released}
  def next(state, :refund) when state in [:paid, :deposit_paid, :fulfilled], do: {:ok, :refunded}
  def next(state, event), do: {:error, {:invalid, state, event}}
end
