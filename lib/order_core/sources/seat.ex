defmodule OrderCore.Sources.Seat do
  @moduledoc "Seats below a capacity: events and classes."

  @behaviour OrderCore.Source

  alias OrderCore.Store

  @spec put(Store.t(), String.t(), map()) :: :ok
  def put(store, ref, %{amount: _, currency: _, title: _, capacity: capacity} = event)
      when is_integer(capacity) and capacity >= 0,
      do: Store.write(store, {:seats, ref}, Map.put(event, :taken, %{}))

  @spec free(Store.t(), String.t()) :: non_neg_integer() | nil
  def free(store, ref),
    do: with(%{} = event <- Store.get(store, {:seats, ref}), do: event.capacity - taken(event))

  defp taken(%{taken: taken}), do: taken |> Map.values() |> Enum.map(&elem(&1, 0)) |> Enum.sum()

  @impl true
  def price(ref, opts) do
    case Store.get(Keyword.fetch!(opts, :store), {:seats, ref}) do
      %{amount: amount, currency: currency, title: title} ->
        {:ok, %{amount: amount, currency: currency}, title}

      nil ->
        {:error, :unavailable}
    end
  end

  @impl true
  def hold(ref, quantity, order_id, tx) do
    :ok = Store.lock(tx, {:seats, ref})

    case Store.get(tx, {:seats, ref}) do
      %{taken: %{^order_id => _}} ->
        :ok

      %{capacity: capacity, taken: taken} = event ->
        if taken(event) + quantity <= capacity,
          do:
            Store.put(tx, {:seats, ref}, %{
              event
              | taken: Map.put(taken, order_id, {quantity, :held})
            }),
          else: {:error, :sold_out}

      nil ->
        {:error, :sold_out}
    end
  end

  @impl true
  def confirm(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:seats, ref})

    case Store.get(tx, {:seats, ref}) do
      %{taken: %{^order_id => {quantity, _}} = taken} = event ->
        Store.put(tx, {:seats, ref}, %{
          event
          | taken: Map.put(taken, order_id, {quantity, :confirmed})
        })

      _ ->
        :ok
    end
  end

  @impl true
  def release(ref, _quantity, order_id, tx) do
    :ok = Store.lock(tx, {:seats, ref})

    case Store.get(tx, {:seats, ref}) do
      %{taken: %{^order_id => {_quantity, :held}} = taken} = event ->
        Store.put(tx, {:seats, ref}, %{event | taken: Map.delete(taken, order_id)})

      _ ->
        :ok
    end
  end
end
