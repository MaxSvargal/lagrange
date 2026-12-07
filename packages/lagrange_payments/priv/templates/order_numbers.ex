defmodule MyApp.Payments.OrderNumbers do
  @moduledoc "`PaymentProviders.OrderNumbers` over `MyApp.Content.OrderNumber`."

  @behaviour PaymentProviders.OrderNumbers

  @max 2_147_483_647
  @tries 5

  @impl true
  def number(key) do
    case current(key) do
      {:ok, row} ->
        {:ok, row.number, {:existing, row.taken_at}}

      :none ->
        case take(key, 0, @tries) do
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

    with {:ok, row, _taken} <- take(key, generation, @tries), do: {:ok, row.number}
  end

  defp take(_key, _generation, 0), do: {:error, :order_numbers_exhausted}

  defp take(key, generation, tries) do
    attrs = %{key: key, generation: generation, number: :rand.uniform(@max)}

    case MyApp.Content.take_order_number(attrs) do
      {:ok, row} ->
        {:ok, row, :new}

      {:error, _taken} ->
        case current(key) do
          {:ok, row} when row.generation >= generation -> {:ok, row, :existing}
          _not_yet -> take(key, generation, tries - 1)
        end
    end
  end

  defp current(key) do
    case MyApp.Content.current_order_number(key) do
      {:ok, row} -> {:ok, row}
      {:error, _none} -> :none
    end
  end
end
