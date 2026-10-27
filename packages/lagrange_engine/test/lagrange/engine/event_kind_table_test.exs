defmodule Lagrange.Engine.EventKindTableTest do
  @moduledoc "`engine/FR-545/S1`: the requirement's table of event kinds and `Lagrange.Engine.RunEvent.kinds/0` agree."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.RunEvent

  @spec_path Path.expand("../../../../../openspec/specs/engine/spec.md", __DIR__)
  @declared_by_a_product ~w(proof_passed proof_not_run)

  @tag scenario: "engine/FR-545/S1"
  test "every kind has a row in engine/FR-545 and every row names a kind" do
    listed = requirement_kinds()
    kinds = Enum.map(RunEvent.kinds(), &to_string/1)

    assert kinds -- listed == [],
           "no row in engine/FR-545 for: #{inspect(kinds -- listed)}"

    assert (listed -- kinds) -- @declared_by_a_product == [],
           "engine/FR-545 lists kinds the engine does not have: #{inspect(listed -- kinds)}"
  end

  defp requirement_kinds do
    [_, rest] =
      @spec_path
      |> File.read!()
      |> String.split("`engine/FR-545`", parts: 2)

    rest
    |> String.split("\n####", parts: 2)
    |> hd()
    |> String.split("\n")
    |> Enum.filter(&String.starts_with?(&1, "| `"))
    |> Enum.flat_map(fn row ->
      row |> String.split("|", trim: true) |> hd() |> then(&Regex.scan(~r/`([a-z_]+)`/, &1))
    end)
    |> Enum.map(fn [_, kind] -> kind end)
  end
end
