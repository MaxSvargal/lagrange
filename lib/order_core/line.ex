defmodule OrderCore.Line do
  @moduledoc "One line of an order, priced and titled by its source at placement."

  @enforce_keys [:source, :ref, :quantity, :unit, :currency, :title]
  defstruct [:source, :ref, :quantity, :unit, :currency, :title, kind: :item, opts: []]

  @type t :: %__MODULE__{
          source: module(),
          ref: String.t(),
          quantity: pos_integer(),
          unit: non_neg_integer(),
          currency: String.t(),
          title: String.t(),
          kind: atom(),
          opts: keyword()
        }

  @doc "A line from a buyer's request; any price or title the request carries is ignored."
  @spec from_source(map(), keyword()) :: {:ok, t()} | {:error, :unavailable}
  def from_source(%{source: source, ref: ref, quantity: quantity} = request, opts \\ [])
      when is_integer(quantity) and quantity > 0 do
    line_opts = Map.get(request, :opts, [])

    with {:ok, %{amount: amount, currency: currency}, title} <-
           source.price(ref, Keyword.merge(opts, line_opts)) do
      {:ok,
       %__MODULE__{
         source: source,
         ref: ref,
         quantity: quantity,
         unit: amount,
         currency: PaymentProviders.Money.normalize(currency),
         title: title,
         kind: Map.get(request, :kind, :item),
         opts: line_opts
       }}
    end
  end

  @spec subtotal(t()) :: non_neg_integer()
  def subtotal(%__MODULE__{unit: unit, quantity: quantity}), do: unit * quantity
end
