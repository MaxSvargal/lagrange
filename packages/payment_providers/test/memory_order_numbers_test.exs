defmodule PaymentProviders.MemoryOrderNumbersTest do
  # Sync: node_global -- PaymentProviders.Test.MemoryOrderNumbers is one named process for the whole run.
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias PaymentProviders.Test.MemoryOrderNumbers

  setup do
    start_supervised!(MemoryOrderNumbers)
    :ok
  end

  property "a key keeps its number, keys never share one, and renumbering never reuses one" do
    check all(
            keys <- list_of(string(:printable, min_length: 1), min_length: 1, max_length: 30),
            renumbered <- list_of(member_of(keys), max_length: 5)
          ) do
      prefix = System.unique_integer([:positive]) |> to_string()
      keys = Enum.map(keys, &(prefix <> &1))
      renumbered = Enum.map(renumbered, &(prefix <> &1))

      first = Map.new(keys, &{&1, number!(&1)})
      assert Enum.all?(keys, &(number!(&1) == first[&1]))

      retired = Map.values(first)

      fresh =
        Enum.map(renumbered, fn key ->
          {:ok, n} = MemoryOrderNumbers.renumber(key)
          n
        end)

      assert Enum.uniq(fresh) == fresh
      assert MapSet.disjoint?(MapSet.new(fresh), MapSet.new(retired))

      current = keys |> Enum.uniq() |> Enum.map(&number!/1)
      assert Enum.uniq(current) == current
      assert Enum.all?(current ++ fresh, &(&1 in 1..2_147_483_647))
    end
  end

  test "a repeated take answers when the number was taken" do
    assert {:ok, n, :new} = MemoryOrderNumbers.number("k")
    assert {:ok, ^n, {:existing, %DateTime{}}} = MemoryOrderNumbers.number("k")
  end

  defp number!(key) do
    {:ok, n, _taken} = MemoryOrderNumbers.number(key)
    n
  end
end
