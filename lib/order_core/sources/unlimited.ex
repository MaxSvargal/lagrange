defmodule OrderCore.Sources.Unlimited do
  @moduledoc "Nothing to hold: digital goods and plans."

  @behaviour OrderCore.Source

  alias OrderCore.Store

  @spec put(Store.t(), String.t(), map()) :: :ok
  def put(store, ref, %{amount: _, currency: _, title: _} = item),
    do: Store.write(store, {:item, ref}, item)

  @impl true
  def price(ref, opts) do
    case Store.get(Keyword.fetch!(opts, :store), {:item, ref}) do
      %{amount: amount, currency: currency, title: title} ->
        {:ok, %{amount: amount, currency: currency}, title}

      nil ->
        {:error, :unavailable}
    end
  end

  @impl true
  def hold(_ref, _quantity, _order_id, _tx), do: :ok

  @impl true
  def confirm(_ref, _quantity, _order_id, _tx), do: :ok

  @impl true
  def release(_ref, _quantity, _order_id, _tx), do: :ok
end
