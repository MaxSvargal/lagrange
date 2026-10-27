defmodule LagrangeGen.AtomSourceTest do
  # Sync: node_global -- the atom table is one per node
  use ExUnit.Case, async: false
  use ExUnitProperties

  @operators ~w(+ - * / < > = | & ^ ~ ! . : @ \\ % { } [ ] < >)

  defp names do
    one_of([
      string(:printable, min_length: 1, max_length: 12),
      string(:alphanumeric, min_length: 1, max_length: 12),
      string([?a..?z, ?A..?Z, ?0..?9, ?_, ?@, ?!, ??, ?-, ?\s, ?", ?\\, ?#, ?é], max_length: 12),
      map(string([?a..?z, ?A..?Z, ?0..?9, ?_, ?.], max_length: 10), &("Elixir." <> &1)),
      map(list_of(member_of(@operators), min_length: 1, max_length: 3), &Enum.join/1),
      member_of(
        ~w(nil true false Elixir Elixir.Elixir Elixir.Elixir.A not\ in and when ... ..// <|>)
      )
    ])
  end

  property "atom_source/1 writes what inspect(String.to_atom/1) writes, without the atom" do
    check all(name <- names(), max_runs: 400) do
      source = LagrangeGen.atom_source(name)
      keyword = LagrangeGen.atom_keys_source([{name, "1"}], :keyword)
      map = LagrangeGen.atom_keys_source([{name, "1"}], :map)
      atom = String.to_atom(name)

      assert source == inspect(atom), name
      assert keyword == inspect([{atom, 1}]), name
      assert map == inspect(%{atom => 1}), name
    end
  end

  test "an atom that does not exist yet stays uncreated" do
    name = "lagrange_gen_atom_source_#{System.unique_integer([:positive])}"
    LagrangeGen.atom_keys_source([{name <> "_warm", "1"}, {name <> " warm", "1"}], :map)
    before = :erlang.system_info(:atom_count)

    assert LagrangeGen.atom_source(name) == ":" <> name
    assert LagrangeGen.atom_source(name <> " x") == ~s(:"#{name} x")
    assert LagrangeGen.atom_keys_source([{name, "1"}], :map) == "%{#{name}: 1}"
    assert :erlang.system_info(:atom_count) == before
  end
end
