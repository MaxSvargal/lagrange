if Mix.env() == :test do
  defmodule Lagrange.Examples.Pairs do
    @moduledoc """
    A strength-2 covering array (`verification/FR-1242`): the fewest rows a
    greedy pass finds in which every pair of values of any two dimensions is
    in some row. The pass reads no clock and no seed, so one set of
    dimensions always gives one array.
    """
    @moduledoc tier: :internal

    @doc """
    The rows covering every pair of `dimensions`' values: each step takes the
    row that covers the most pairs not yet covered, the first in product order
    of equals.
    """
    @spec rows([[term(), ...]]) :: [[term()]]
    def rows(dimensions) do
      product = product(dimensions)
      pairs = Map.new(product, &{&1, pairs(&1)})
      wanted = pairs |> Map.values() |> Enum.concat() |> MapSet.new()
      cover(product, pairs, wanted, [])
    end

    defp cover(product, pairs, wanted, rows) do
      if MapSet.size(wanted) == 0 do
        Enum.reverse(rows)
      else
        row = Enum.max_by(product, fn row -> Enum.count(pairs[row], &(&1 in wanted)) end)
        cover(product, pairs, MapSet.difference(wanted, MapSet.new(pairs[row])), [row | rows])
      end
    end

    @doc "Every pair of a row: `{{dimension, value}, {dimension, value}}`, dimensions by position."
    @spec pairs([term()]) :: [{{non_neg_integer(), term()}, {non_neg_integer(), term()}}]
    def pairs(row) do
      indexed = Enum.with_index(row, &{&2, &1})
      for {i, _} = left <- indexed, {j, _} = right <- indexed, i < j, do: {left, right}
    end

    @doc "Every row of `dimensions`, in order."
    @spec product([[term()]]) :: [[term()]]
    def product([]), do: [[]]

    def product([values | rest]),
      do: for(value <- values, row <- product(rest), do: [value | row])

    @doc "Whether two dimensions vary, so that a pair of values is an interaction."
    @spec interacting?([[term()]]) :: boolean()
    def interacting?(dimensions), do: Enum.count(dimensions, &match?([_, _ | _], &1)) > 1
  end
end
