defmodule Gatehouse.OpenSpec.SharedInputsTest do
  # protects: the checks of one run share one read of the definitions (gates/FR-028)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{DependencyMet, SpecRefs, Tree}
  alias Gatehouse.SourceCache

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["apps"], source_dirs: ["lib"], refs: "refs.baseline")
    put(root, "refs.baseline", "")
    put(root, "apps/demo/lib/demo.ex", "defmodule Demo do\nend\n")
    put(root, "apps/demo/test/test_helper.exs", "")
    put(root, "openspec/specs/demo/spec.md", "# demo\n\nPosts through `Demo.Added`.\n")

    change(root, "A", %{
      "contract.yaml" =>
        "status: draft\nresources:\n  - module: Demo.Added\n    app: demo\nscenarios: []\n",
      "tasks.md" => "- [ ] 1.1 Add the module\n"
    })

    put(root, "openspec/changes/A/.openspec.yaml", "status: approved\n")

    change(root, "B", %{"tasks.md" => "- [ ] 1.1 Use `Demo.Added`\n"})
    put(root, "openspec/changes/B/.openspec.yaml", "status: approved\ndepends_on: [A]\n")
    commit(root, "tree")
    :ok
  end

  defp seen(root) do
    %{
      refs: SpecRefs.findings(root) |> messages(),
      dependency: DependencyMet.verdicts(Tree.load(root), [{"B", "A"}])[{"B", "A"}]
    }
  end

  @tag scenario: "gates/FR-028/S2"
  test "gates/FR-028/S2 shared inputs are read once per run", %{tmp_dir: root} do
    SourceCache.memoized(fn _memo ->
      assert [missing] = SpecRefs.findings(root) |> messages()
      assert missing =~ "`Demo.Added` names nothing in the tree"

      put(root, "apps/demo/lib/demo/added.ex", "defmodule Demo.Added do\nend\n")

      assert {:unmet, reason} = DependencyMet.verdicts(Tree.load(root), [{"B", "A"}])[{"B", "A"}]
      assert reason =~ "`Demo.Added`, which the tree does not define"
    end)

    assert SourceCache.memoized(fn _memo -> seen(root) end) == %{refs: [], dependency: :met}
  end
end
