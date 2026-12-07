defmodule OrderCore.Fulfilment.Download do
  @moduledoc """
  A paid `:download` line's link, signed with the store's secret and valid
  for its days and uses: 7 and 5 unless the line's `opts` declare `:days`
  or `:uses` (`billing/FR-1965`). Options: `:store`, `:secret`, `:now`.
  """

  @behaviour OrderCore.Fulfilment

  alias OrderCore.{Order, Store}

  @salt "order_core download"
  @days 7
  @uses 5
  @paid [:paid, :fulfilled]

  @impl true
  def fulfil(%Order{} = order, line, opts) do
    store = Keyword.fetch!(opts, :store)

    with :ok <- payable(OrderCore.get(store, order.id)) do
      id = 16 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
      now = Keyword.get(opts, :now, DateTime.utc_now())

      :ok =
        Store.write(store, {:download, id}, %{
          order_id: order.id,
          ref: line.ref,
          uses: 0,
          max_uses: Keyword.get(line.opts, :uses, @uses),
          expires_at: DateTime.add(now, Keyword.get(line.opts, :days, @days) * 86_400)
        })

      {:ok, Plug.Crypto.sign(Keyword.fetch!(opts, :secret), @salt, id, max_age: :infinity)}
    end
  end

  @doc "Spends one use of `link`, answering what it downloads."
  @spec fetch(String.t(), keyword()) ::
          {:ok, %{order_id: String.t(), ref: String.t()}}
          | {:error, :invalid | :expired | :used_up | :refunded | :unpaid}
  def fetch(link, opts) do
    store = Keyword.fetch!(opts, :store)
    now = Keyword.get(opts, :now, DateTime.utc_now())

    case Plug.Crypto.verify(Keyword.fetch!(opts, :secret), @salt, link, max_age: :infinity) do
      {:ok, id} -> spend(store, id, now)
      {:error, _reason} -> {:error, :invalid}
    end
  end

  @doc "A new link for the `ref` line of a paid order, as asked from its page."
  @spec renew(String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, :not_found | :refunded | :unpaid}
  def renew(order_id, ref, opts) do
    with %Order{} = order <- OrderCore.get(Keyword.fetch!(opts, :store), order_id),
         :ok <- payable(order),
         %{} = line <- Enum.find(order.lines, &(&1.ref == ref and &1.kind == :download)) do
      fulfil(order, line, opts)
    else
      nil -> {:error, :not_found}
      error -> error
    end
  end

  defp spend(store, id, now) do
    Store.transaction(store, fn tx ->
      :ok = Store.lock(tx, {:download, id})

      with %{} = download <- Store.get(tx, {:download, id}) || {:error, :invalid},
           :ok <- payable(Store.get(tx, {:order, download.order_id})),
           :ok <- within(download, now) do
        :ok = Store.put(tx, {:download, id}, %{download | uses: download.uses + 1})
        {:ok, Map.take(download, [:order_id, :ref])}
      end
    end)
  end

  defp payable(%Order{state: state}) when state in @paid, do: :ok
  defp payable(%Order{state: :refunded}), do: {:error, :refunded}
  defp payable(%Order{}), do: {:error, :unpaid}
  defp payable(nil), do: {:error, :not_found}

  defp within(download, now) do
    cond do
      DateTime.compare(now, download.expires_at) != :lt -> {:error, :expired}
      download.uses >= download.max_uses -> {:error, :used_up}
      true -> :ok
    end
  end
end
