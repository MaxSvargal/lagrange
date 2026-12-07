defmodule OrderCore.Fulfilment do
  @moduledoc """
  How a paid line reaches its buyer (`billing/FR-1965`). A line's `kind`
  is one of `kinds/0`; `OrderCore.Fulfilment.Download` fulfils `:download`.
  """

  @kinds [:pickup, :delivery, :download, :booking, :access, :none]

  @type kind :: :pickup | :delivery | :download | :booking | :access | :none

  @callback fulfil(OrderCore.Order.t(), OrderCore.Line.t(), keyword()) ::
              {:ok, term()} | {:error, term()}

  @spec kinds() :: [kind()]
  def kinds, do: @kinds
end
