# protects: testing/FR-1494
defmodule Gatehouse.Tests.LockSelectionTest do
  use ExUnit.Case, async: true

  import Gatehouse.LockFixture

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp select(root, mode) do
    graph = Closure.build(root, mode: mode, ports: %{})
    Affected.select(root, ["--since", "main", "--explain", "--dry-run"], graph: graph)
    lines()
  end

  for {mode, globals, label} <- [
        {:module, "", "the default globals"},
        {:node, ~s|globals: ["mix.lock", "config/**"],\n      |, "a product listing mix.lock"}
      ] do
    @tag scenario: "testing/FR-1494/S1"
    test "a pin bump selects what loads the changed module, #{mode} closure, #{label}",
         %{tmp_dir: root} do
      {_old, new} = single!(root, unquote(globals))
      GitFixture.put!(root, "mix.lock", lock(dep: git_entry(new)))

      assert select(root, unquote(mode)) == [
               "1 of 2 test files selected",
               "  #{x()}  <- mix.lock dep: lib/dep/a.ex"
             ]
    end
  end

  @tag scenario: "testing/FR-1494/S2"
  test "an unreadable revision selects the apps that depend on the dependency",
       %{tmp_dir: root} do
    {_old, new} = dep!(Path.join(root, "deps/dep"))
    umbrella!(root, String.duplicate("f", 40))
    GitFixture.put!(root, "mix.lock", lock(dep: git_entry(new), jason: hex_entry("1.0.0")))

    assert select(root, :module) == [
             "1 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- mix.lock dep: revision unreadable"
           ]
  end

  @tag scenario: "testing/FR-1494/S2"
  test "a Hex entry selects every app that reaches it", %{tmp_dir: root} do
    {old, _new} = dep!(Path.join(root, "deps/dep"))
    umbrella!(root, old)
    GitFixture.put!(root, "mix.lock", lock(dep: git_entry(old), jason: hex_entry("1.1.0")))

    assert select(root, :node) == [
             "2 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- mix.lock jason: hex",
             "  apps/two/test/two_test.exs  <- mix.lock jason: hex"
           ]
  end
end
