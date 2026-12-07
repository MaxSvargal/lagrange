defmodule OrderCore.Promo do
  @moduledoc """
  Promo codes (`billing/FR-1963`): a code applies within its window, above
  its minimum, to the lines it names, within its total and per-buyer
  limits. A use is held when an order is placed, counted when it is paid
  and given back when it is released, so the last use is spent once.

  A code: `code` (matched case-insensitively), `kind` (`:percent`,
  `:amount`, `:free_delivery`), `value`, and optionally `applies_to`
  (`:all` or source refs), `min_subtotal`, `starts_at`, `ends_at`,
  `max_uses`, `per_buyer` (by the order's `:buyer`).
  """

  alias OrderCore.Store

  @type reason :: :unknown | :not_started | :expired | :below_minimum | :used_up | :already_used

  @fields [
    :code,
    :kind,
    :value,
    :min_subtotal,
    :starts_at,
    :ends_at,
    :max_uses,
    :per_buyer,
    applies_to: :all,
    held: %{},
    used: %{}
  ]
  defstruct @fields

  @type t :: %__MODULE__{}

  @spec put(Store.t(), map()) :: :ok
  def put(store, %{code: code, kind: kind, value: value} = attrs)
      when kind in [:percent, :amount, :free_delivery] and is_integer(value) and value >= 0 do
    code = code(code)
    promo = struct!(__MODULE__, Map.put(attrs, :code, code))
    Store.write(store, {:promo, code}, promo)
  end

  @spec get(Store.t(), String.t()) :: t() | nil
  def get(store, code), do: Store.get(store, {:promo, code(code)})

  @doc "Uses counted by paid orders."
  @spec uses(Store.t(), String.t()) :: non_neg_integer()
  def uses(store, code), do: with(%__MODULE__{used: used} <- get(store, code), do: map_size(used))

  @doc """
  Holds one use of `code` for `order_id` inside `tx`, answering the price
  adjustment, or the reason the code does not apply.
  """
  @spec hold(Store.t(), String.t(), String.t(), term(), integer(), DateTime.t()) ::
          {:ok, map()} | {:error, reason()}
  def hold(tx, code, order_id, buyer, subtotal, now) do
    key = {:promo, code(code)}
    :ok = Store.lock(tx, key)

    with %__MODULE__{} = promo <- Store.get(tx, key) || {:error, :unknown},
         :ok <- applies(promo, order_id, buyer, subtotal, now) do
      :ok = Store.put(tx, key, %{promo | held: Map.put(promo.held, order_id, buyer)})
      {:ok, Map.take(promo, [:code, :kind, :value, :applies_to])}
    end
  end

  @doc "Counts the use `order_id` holds."
  @spec count(Store.t(), String.t(), String.t()) :: :ok
  def count(tx, code, order_id) do
    update(tx, code, fn promo ->
      case Map.fetch(promo.held, order_id) do
        {:ok, buyer} ->
          %{
            promo
            | held: Map.delete(promo.held, order_id),
              used: Map.put(promo.used, order_id, buyer)
          }

        :error ->
          promo
      end
    end)
  end

  @doc "Gives back the use `order_id` holds."
  @spec release(Store.t(), String.t(), String.t()) :: :ok
  def release(tx, code, order_id),
    do: update(tx, code, &%{&1 | held: Map.delete(&1.held, order_id)})

  defp update(tx, code, fun) do
    key = {:promo, code(code)}
    :ok = Store.lock(tx, key)

    case Store.get(tx, key) do
      nil -> :ok
      promo -> Store.put(tx, key, fun.(promo))
    end
  end

  defp applies(promo, order_id, buyer, subtotal, now) do
    uses = Map.merge(promo.held, promo.used) |> Map.delete(order_id)

    cond do
      promo.starts_at && DateTime.compare(now, promo.starts_at) == :lt ->
        {:error, :not_started}

      promo.ends_at && DateTime.compare(now, promo.ends_at) != :lt ->
        {:error, :expired}

      promo.min_subtotal && subtotal < promo.min_subtotal ->
        {:error, :below_minimum}

      promo.max_uses && map_size(uses) >= promo.max_uses ->
        {:error, :used_up}

      promo.per_buyer && buyer != nil && by(uses, buyer) >= promo.per_buyer ->
        {:error, :already_used}

      true ->
        :ok
    end
  end

  defp by(uses, buyer), do: Enum.count(uses, fn {_order, user} -> user == buyer end)

  @doc "A code as it is stored: trimmed and upper case."
  @spec code(String.t()) :: String.t()
  def code(code), do: code |> String.trim() |> String.upcase()
end
