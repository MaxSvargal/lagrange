defmodule OrderCore.Source do
  @moduledoc """
  Where a line comes from: it prices the line and holds it while the buyer
  pays. Every call but `price/2` runs inside the store's transaction `tx`.
  """

  @type ref :: String.t()
  @type money :: %{amount: non_neg_integer(), currency: String.t()}

  @callback price(ref(), opts :: keyword()) ::
              {:ok, money(), title :: String.t()} | {:error, :unavailable}
  @callback hold(ref(), quantity :: pos_integer(), order_id :: String.t(), tx :: term()) ::
              :ok | {:error, :sold_out | :taken}
  @callback confirm(ref(), quantity :: pos_integer(), order_id :: String.t(), tx :: term()) :: :ok
  @callback release(ref(), quantity :: pos_integer(), order_id :: String.t(), tx :: term()) :: :ok
end
