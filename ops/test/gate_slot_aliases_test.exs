defmodule Ops.GateSlotAliasesTest do
  @moduledoc "The root `mix.exs` seats its gate commands (`testing/FR-1181`, `gates/FR-058`)."
  use ExUnit.Case, async: true

  @mix_exs Path.expand("../../mix.exs", __DIR__)
  @door ~w(test.affected test.contracts test.tiers test.live)
  @heavy ~w(test.lanes gatehouse.handback)

  defp aliases do
    {:ok, ast} = @mix_exs |> File.read!() |> Code.string_to_quoted()

    {_, rows} =
      Macro.prewalk(ast, nil, fn
        {:defp, _, [{:aliases, _, _}, [do: body]]} = node, nil -> {node, body}
        node, rows -> {node, rows}
      end)

    {rows, _} = Code.eval_quoted(Macro.prewalk(rows, &plain/1))
    Map.new(rows, fn {name, row} -> {to_string(name), row} end)
  end

  defp plain({:++, _, [rows, _]}), do: rows
  defp plain({:&, _, [{:/, _, [{name, _, _}, _arity]}]}) when is_atom(name), do: name
  defp plain({:&, _, _}), do: :function
  defp plain({{:., _, [{:__aliases__, _, [:GateSlot]}, :alias]}, _, args}), do: {:slot, args}
  defp plain(node), do: node

  describe "testing/FR-1181/S8" do
    @tag subject: "testing/FR-1181/S8"
    test "testing/FR-1181/S8 the gate commands take a slot, the heavy ones as heavy" do
      rows = aliases()

      for name <- @door do
        assert ["gatehouse.door " <> ^name, _command] = rows[name], "#{name} takes no seat"
      end

      for name <- @heavy do
        assert {:slot, [_command, [heavy: true]]} = rows[name], "#{name} takes no heavy gate slot"
      end

      assert [:prepare_deps, {:slot, ["gatehouse.run prepush", [heavy: true]]}] = rows["prepush"]

      assert ["gatehouse.door openspec.check --kind light", "openspec.check"] =
               rows["openspec.check"]

      assert [:prepare_deps, {:slot, ["gatehouse.run precommit"]}] = rows["precommit"]
      assert [_door, "gatehouse.lanes --set contracts"] = rows["test.contracts"]
    end
  end
end
