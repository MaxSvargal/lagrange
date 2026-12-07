# protects: coding-loop/FR-493 metrics opens with the base's dependency chains beside their
# ceilings, and the watch keeps one orchestrator item while a figure is above its ceiling
defmodule Lagrange.Loop.MetricsChainsTest do
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.Store.Item

  defp said do
    receive do
      {:mix_shell, :info, [text]} -> [text | said()]
    after
      0 -> []
    end
  end

  defp ticked(box), do: "## 1. Work\n\n- [#{box}] 1.1 Do the work {tokens: 1000}\n"

  defp ceilings(share, chain) do
    %{
      "blocked_share.ceiling" => "#{share}\n",
      "longest_chain.ceiling" => "#{chain}\n"
    }
  end

  @tag scenario: "coding-loop/FR-493/S1"
  test "coding-loop/FR-493/S1 the figures open the report", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "a" => planned(),
          "b" => planned("status: approved\ndepends_on: [a]\n"),
          "c" => planned("status: approved\n", %{tasks: ticked("x")}),
          "d" => planned()
        },
        files: ceilings(30, 3)
      )

    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert [json] = said()
    assert [_day, %{"day" => "total", "chains" => chains}] = JSON.decode!(json)

    assert %{
             "waiting_share" => %{"value" => 25, "ceiling" => 30},
             "longest_chain" => %{"value" => 2, "ceiling" => 3, "from" => "b", "to" => "a"},
             "finished" => %{"value" => 1, "changes" => ["c"]}
           } = chains

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1"]) end)

    assert [
             "waiting on a dependency: 25%, ceiling 30%",
             "longest chain: 2, from b to a, ceiling 3",
             "every task ticked, not archived: 1 (c)",
             day | _
           ] = said()

    assert day =~ ~r/^\d{4}-\d{2}-\d{2}  idle/
  end

  defp chain_items(root) do
    Item |> Ash.Query.filter(repo_root == ^root and kind == "chains") |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-493/S2"
  test "coding-loop/FR-493/S2 an item while the base is above a ceiling", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "a" => planned(),
          "b" => planned("status: approved\ndepends_on: [a]\n"),
          "c" => planned("status: approved\ndepends_on: [b]\n"),
          "f" => planned("status: approved\ndepends_on: [c]\n")
        },
        files: ceilings(100, 3)
      )

    tick(root)
    tick(root)

    assert [item] = chain_items(root)
    assert item.addressee == "orchestrator"
    assert item.closed_at == nil
    assert item.reason =~ "longest chain 4 is above its ceiling 3"
    assert item.reason =~ "runs from f to a"

    write!(root, "openspec/changes/a/tasks.md", ticked("x"))
    git!(root, ["commit", "-qam", "a is done"])
    tick(root)

    assert [%{closed_at: closed}] = chain_items(root)
    assert closed != nil
  end

  @tag subject: "Lagrange.Loop.Status.chains/3"
  test "the figures come from the roadmap the tick already built", %{dir: dir} do
    root =
      repo!(
        dir,
        %{"a" => planned(), "b" => planned("status: approved\ndepends_on: [a]\n")},
        files: ceilings(30, 3)
      )

    settings = Gatehouse.OpenSpec.settings(root)
    roadmap = Gatehouse.OpenSpec.Roadmap.build(root, settings)
    File.rm_rf!(Path.join(root, "openspec/changes/b"))

    assert %{"longest_chain" => %{"value" => 2, "from" => "b", "to" => "a"}} =
             Lagrange.Loop.Status.chains(root, settings, roadmap)

    assert %{"longest_chain" => %{"value" => 1}} = Lagrange.Loop.Status.chains(root, settings)
  end
end
