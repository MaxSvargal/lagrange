defmodule Gatehouse.GraphContextsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Brief
  alias Gatehouse.Graph
  alias Gatehouse.Graph.Contexts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @declared [
    {"Shop", [layer: :l2, exports: []]},
    {"Orders", [layer: :l1, rank: 1, exports: [Shop.Orders]]}
  ]

  defp project(dir, contexts) do
    lib = Path.join(dir, "lib/shop/orders")
    File.mkdir_p!(lib)
    File.write!(Path.join(lib, "orders.ex"), "defmodule Shop.Orders do\nend\n")

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [
      gates: [],
      brief: [trees: [{".", "lib/shop"}], tests: "test/shop"],
      graph: [namespace: Shop, contexts: #{inspect(contexts)}]
    ]
    """)

    dir
  end

  defp brief(root, name) do
    {:ok, settings} = Brief.settings(root)
    {:ok, brief} = Brief.brief(name, settings)
    brief
  end

  @tag scenario: "platform/FR-091/S1"
  test "contexts written in .gatehouse.exs read as the same contexts in a file do", %{
    tmp_dir: dir
  } do
    inline = project(Path.join(dir, "inline"), @declared)
    filed = project(Path.join(dir, "filed"), "contexts.exs")
    File.write!(Path.join(filed, "contexts.exs"), inspect(@declared))

    assert Graph.config(inline)[:contexts] == @declared
    assert Graph.config(inline)[:contexts] == Graph.config(filed)[:contexts]

    inline_brief = brief(inline, "Orders")
    filed_brief = brief(filed, "Orders")
    assert inline_brief.layer == :l1
    assert inline_brief.exports == filed_brief.exports
    assert inline_brief.rank == filed_brief.rank
    assert inline_brief.callees == filed_brief.callees
  end

  @tag scenario: "platform/FR-091/S2"
  test "a contexts: that names a file still reads that file", %{tmp_dir: dir} do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "contexts.exs"), ~s(%{"Orders" => [layer: :l1]}))
    root = project(dir, "contexts.exs")

    assert Graph.config(root)[:contexts] == %{"Orders" => [layer: :l1]}
    assert brief(root, "Orders").layer == :l1
  end

  @tag subject: "Gatehouse.Graph.Contexts.load/2/none-declared"
  test "no contexts: reads as none", %{tmp_dir: dir} do
    assert Contexts.load(dir, nil) == []
  end

  @tag subject: "Gatehouse.Brief.main/2/unknown-inline-context"
  test "an unknown context under an inline declaration names the config that declares", %{
    tmp_dir: dir
  } do
    root = project(dir, @declared)
    error = assert_raise Mix.Error, fn -> Brief.main(["Nowhere"], root) end
    assert error.message == "unknown context; .gatehouse.exs declares: Orders, Shop"
  end
end
