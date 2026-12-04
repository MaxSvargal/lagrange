defmodule LagrangeGen.GeneratedDependenciesTest do
  @moduledoc "`platform/FR-251`: a generated application lists the library that provides `Lagrange.Resource`."
  use ExUnit.Case, async: true

  @lagrange_app Path.expand("../../../lagrange_app/mix.exs", __DIR__)

  defp app_deps do
    {:ok, ast} = Code.string_to_quoted(File.read!(@lagrange_app))

    {_, lists} =
      Macro.prewalk(ast, [], fn
        {:defp, _, [{:deps, _, _}, [do: list]]} = node, acc -> {node, [list | acc]}
        node, acc -> {node, acc}
      end)

    for list <- lists, dep <- List.wrap(list) do
      case dep do
        {name, _} when is_atom(name) -> name
        {:{}, _, [name | _]} when is_atom(name) -> name
        other -> Macro.to_string(other)
      end
    end
  end

  describe "platform/FR-251/S1" do
    @describetag scenario: "platform/FR-251/S1"

    @tag subject: "platform/FR-251/S1"
    test "the scaffold lists lagrange_resource" do
      entries = Enum.map(LagrangeGen.dependencies(), &elem(Code.eval_string(&1), 0))

      assert {:lagrange_resource, opts} = List.keyfind(entries, :lagrange_resource, 0),
             "LagrangeGen.dependencies/0 lists no lagrange_resource"

      assert opts[:path] == "vendor/lagrange_resource"
      refute Keyword.has_key?(opts, :only)

      refute :lagrange_resource in app_deps(),
             "lagrange_app depends on lagrange_resource; the generated application lists it instead"
    end
  end
end
