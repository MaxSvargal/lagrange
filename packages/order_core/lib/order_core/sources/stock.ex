defmodule OrderCore.Sources.Stock do
  @moduledoc "A count of goods: a hold takes from it under its lock, never below zero."

  @behaviour OrderCore.Source

  alias OrderCore.Store

  @doc "Lists `ref` at `amount` in `currency` under `title`, with `count` in stock."
  @spec put(Store.t(), String.t(), map()) :: :ok
  def put(store, ref, %{amount: _, currency: _, title: _, count: count} = item)
      when is_integer(count) and count >= 0,
      do: Store.write(store, {:stock, ref}, item)

  @spec count(Store.t(), String.t()) :: non_neg_integer() | nil
  def count(store, ref), do: with(%{count: count} <- Store.get(store, {:stock, ref}), do: count)

  @impl true
  def price(ref, opts) do
    case Store.get(Keyword.fetch!(opts, :store), {:stock, ref}) do
      %{amount: amount, currency: currency, title: title} ->
        {:ok, %{amount: amount, currency: currency}, title}

      nil ->
        {:error, :unavailable}
    end
  end

  @impl true
  def hold(ref, quantity, order_id, tx) do
    :ok = Store.lock(tx, {:stock, ref})

    case Store.get(tx, {:stock, ref}) do
      %{count: count} = item when count >= quantity ->
        :ok = Store.put(tx, {:stock, ref}, %{item | count: count - quantity})
        Store.put(tx, {:stock_hold, {ref, order_id}}, quantity)

      _ ->
        {:error, :sold_out}
    end
  end

  @impl true
  def confirm(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:stock, ref})
    Store.put(tx, {:stock_hold, {ref, order_id}}, nil)
  end

  @impl true
  def release(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:stock, ref})

    case Store.get(tx, {:stock_hold, {ref, order_id}}) do
      nil ->
        :ok

      held ->
        %{count: count} = item = Store.get(tx, {:stock, ref})
        :ok = Store.put(tx, {:stock, ref}, %{item | count: count + held})
        Store.put(tx, {:stock_hold, {ref, order_id}}, nil)
    end
  end
end
