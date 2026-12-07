defmodule OrderCore.Sources.Hold do
  @moduledoc "One slot, a booking: held by one order at a time, taken for good once paid."

  @behaviour OrderCore.Source

  alias OrderCore.Store

  @spec put(Store.t(), String.t(), map()) :: :ok
  def put(store, ref, %{amount: _, currency: _, title: _} = slot),
    do: Store.write(store, {:slot, ref}, Map.merge(slot, %{holder: nil, state: :free}))

  @spec state(Store.t(), String.t()) :: :free | :held | :confirmed | nil
  def state(store, ref), do: with(%{state: state} <- Store.get(store, {:slot, ref}), do: state)

  @impl true
  def price(ref, opts) do
    case Store.get(Keyword.fetch!(opts, :store), {:slot, ref}) do
      %{amount: amount, currency: currency, title: title} ->
        {:ok, %{amount: amount, currency: currency}, title}

      nil ->
        {:error, :unavailable}
    end
  end

  @impl true
  def hold(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:slot, ref})

    case Store.get(tx, {:slot, ref}) do
      %{state: :free} = slot ->
        Store.put(tx, {:slot, ref}, %{slot | state: :held, holder: order_id})

      %{holder: ^order_id} ->
        :ok

      _ ->
        {:error, :taken}
    end
  end

  @impl true
  def confirm(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:slot, ref})

    case Store.get(tx, {:slot, ref}) do
      %{holder: ^order_id} = slot -> Store.put(tx, {:slot, ref}, %{slot | state: :confirmed})
      _ -> :ok
    end
  end

  @impl true
  def release(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:slot, ref})

    case Store.get(tx, {:slot, ref}) do
      %{holder: ^order_id, state: :held} = slot ->
        Store.put(tx, {:slot, ref}, %{slot | state: :free, holder: nil})

      _ ->
        :ok
    end
  end
end
