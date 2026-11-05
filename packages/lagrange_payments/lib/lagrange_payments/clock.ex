defmodule LagrangePayments.Clock do
  @moduledoc """
  The time renewals are scheduled by: the system's
  UTC time, which only a preview with the fake provider configured may move
  ahead, so a month of renewals can be seen in minutes. With a real provider
  configured the offset is ignored and cannot be set.
  """
  @moduledoc tier: :public

  alias LagrangePayments.Provider
  alias LagrangePayments.Providers.Fake

  @doc "Now, as renewals see it."
  @spec now() :: DateTime.t()
  def now, do: DateTime.add(DateTime.utc_now(), offset(), :second)

  @doc "How far ahead of the system the clock is, in seconds."
  @spec offset() :: integer()
  def offset do
    if movable?(), do: Application.get_env(:lagrange_payments, :clock_offset, 0), else: 0
  end

  @doc "Whether the clock may move: the fake provider is configured and no real one is."
  @spec movable?() :: boolean()
  def movable?, do: Fake.configured?() and not Enum.any?(Provider.listed(), & &1.configured?())

  @doc "Moves the clock `seconds` ahead, while `movable?/0`."
  @spec travel(pos_integer()) :: {:ok, DateTime.t()} | {:error, :not_fake}
  def travel(seconds) when is_integer(seconds) and seconds > 0 do
    if movable?() do
      Application.put_env(:lagrange_payments, :clock_offset, offset() + seconds)
      {:ok, now()}
    else
      {:error, :not_fake}
    end
  end

  @doc "Puts the clock back to the system's time."
  @spec reset() :: :ok
  def reset, do: Application.delete_env(:lagrange_payments, :clock_offset)
end
