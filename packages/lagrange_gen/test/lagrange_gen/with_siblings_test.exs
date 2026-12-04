defmodule LagrangeGen.WithSiblingsTest do
  use ExUnit.Case, async: true

  defp package(root, name, deps) do
    File.mkdir_p!(Path.join(root, name))
    entries = Enum.map_join(deps, ", ", &~s({:#{&1}, path: "../#{&1}"}))
    File.write!(Path.join([root, name, "mix.exs"]), "defp deps, do: [#{entries}]")
    {name, Path.join(root, name)}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "LagrangeGen.with_siblings/1/sibling-closure"
  test "a package named by a sibling path at any depth joins the set once", %{tmp_dir: root} do
    package(root, "seat", [])
    package(root, "gates", ["seat"])
    kit = package(root, "kit", ["gates", "seat"])
    app = package(root, "app", [])

    assert Enum.map(LagrangeGen.with_siblings([app, kit]), &elem(&1, 0)) ==
             ["app", "kit", "gates", "seat"]
  end
end
