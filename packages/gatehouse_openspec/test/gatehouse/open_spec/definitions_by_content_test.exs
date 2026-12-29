defmodule Gatehouse.OpenSpec.DefinitionsByContentTest do
  # protects: coding-loop/FR-12418 a checkout whose sources an earlier run scanned scans none of them again
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{DependencyMet, Tree}
  alias Gatehouse.SourceCache

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    Gatehouse.Config.put_scoped(:cache_dir, Path.join(tmp, "cache"))

    roots =
      for name <- ["one", "two"] do
        root = Path.join(tmp, name)
        File.mkdir_p!(root)
        git_init(root)
        config(root, trees: ["apps"], source_dirs: ["lib"])
        put(root, "apps/demo/lib/demo/added.ex", "defmodule Demo.Added do\nend\n")
        put(root, "apps/demo/test/test_helper.exs", "")

        change(root, "A", %{
          "contract.yaml" =>
            "status: draft\nresources:\n  - module: Demo.Added\n    app: demo\nscenarios: []\n",
          "tasks.md" => "- [ ] 1.1 Add the module\n"
        })

        put(root, "openspec/changes/A/.openspec.yaml", "status: approved\n")
        change(root, "B", %{"tasks.md" => "- [ ] 1.1 Use `Demo.Added`\n"})
        put(root, "openspec/changes/B/.openspec.yaml", "status: approved\ndepends_on: [A]\n")
        commit(root, "tree")
        root
      end

    %{roots: roots}
  end

  defp verdict(root) do
    test = self()

    Gatehouse.Config.put_scoped(:file_reader, fn path ->
      send(test, {:read, Path.basename(path)})
      :file.read_file(path, [:raw])
    end)

    tree = Tree.load(root)
    met = SourceCache.memoized(fn _ -> DependencyMet.verdicts(tree, [{"B", "A"}]) end)
    met[{"B", "A"}]
  end

  test "a second checkout of the same content reads no source file", %{roots: [one, two]} do
    assert verdict(one) == :met
    assert_received {:read, "added.ex"}
    assert verdict(two) == :met
    refute_received {:read, "added.ex"}
  end
end
