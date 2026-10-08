defmodule AxonnPayments.Clock do
  @moduledoc """
  The time renewals are scheduled by (`design/FR-340/S3`): the system's
  UTC time, which only a preview with the fake provider configured may move
  ahead, so a month of renewals can be seen in minutes. With a real provider
  the offset is ignored and cannot be set.
  """

  alias AxonnPayments.Providers.Fake

  @doc "Now, as renewals see it."
  @spec now() :: DateTime.t()
  def now, do: DateTime.add(DateTime.utc_now(), offset(), :second)

  @doc "How far ahead of the system the clock is, in seconds."
  @spec offset() :: integer()
  def offset do
    if Fake.configured?(), do: Application.get_env(:axonn_payments, :clock_offset, 0), else: 0
  end

  @doc "Moves the clock `seconds` ahead, while the fake provider is configured."
  @spec travel(pos_integer()) :: {:ok, DateTime.t()} | {:error, :not_fake}
  def travel(seconds) when is_integer(seconds) and seconds > 0 do
    if Fake.configured?() do
      Application.put_env(:axonn_payments, :clock_offset, offset() + seconds)
      {:ok, now()}
    else
      {:error, :not_fake}
    end
  end

  @doc "Puts the clock back to the system's time."
  @spec reset() :: :ok
  def reset, do: Application.delete_env(:axonn_payments, :clock_offset)
end
