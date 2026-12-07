defmodule Lagrange.Billing.OrderNumbers do
  @moduledoc "`PaymentProviders.OrderNumbers` over `Lagrange.Billing.OrderNumber`."
  @moduledoc tier: :public

  @behaviour PaymentProviders.OrderNumbers

  @max 2_147_483_647
  @tries 5

  @impl true
  def number(key) do
    case current(key) do
      {:ok, row} ->
        {:ok, row.number, {:existing, row.taken_at}}

      :none ->
        case take(:take_order_number, key, 0, @tries) do
          {:ok, row, :new} -> {:ok, row.number, :new}
          {:ok, row, :existing} -> {:ok, row.number, {:existing, row.taken_at}}
          error -> error
        end
    end
  end

  @impl true
  def renumber(key) do
    generation =
      case current(key) do
        {:ok, row} -> row.generation + 1
        :none -> 0
      end

    with {:ok, row, _taken} <- take(:renumber_order_number, key, generation, @tries),
         do: {:ok, row.number}
  end

  defp take(_action, _key, _generation, 0), do: {:error, :order_numbers_exhausted}

  defp take(action, key, generation, tries) do
    attrs = %{key: key, generation: generation, number: :rand.uniform(@max)}

    case apply(Lagrange.Billing, action, [attrs, [authorize?: false]]) do
      {:ok, row} ->
        {:ok, row, :new}

      {:error, _taken} ->
        case current(key) do
          {:ok, row} when row.generation >= generation -> {:ok, row, :existing}
          _not_yet -> take(action, key, generation, tries - 1)
        end
    end
  end

  defp current(key) do
    case Lagrange.Billing.current_order_number(key, authorize?: false) do
      {:ok, row} -> {:ok, row}
      {:error, _none} -> :none
    end
  end
end
