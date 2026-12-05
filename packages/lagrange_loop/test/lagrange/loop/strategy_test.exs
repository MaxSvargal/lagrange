# protects: coding-loop/FR-2044 a strategy record per operator, kept apart, a conflict put to the owner once
defmodule Lagrange.Loop.StrategyTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Orchestrator}

  defp revision(dir, name, fields) do
    goal = %{
      id: "green",
      metric: "time_to_green_minutes",
      target: "<= 120",
      date: "2026-12-15",
      source: "vitals:time_to_green_minutes"
    }

    body =
      Map.merge(
        %{
          goals: [goal],
          priority: ["resher/growth"],
          bets: [%{metric: "time_to_green_minutes", expected: "< 120", kill: "no drop by 12-12"}],
          read: ["time_to_green_minutes 190 on 2026-12-05"]
        },
        fields
      )

    path = Path.join(dir, name <> ".exs")
    File.write!(path, inspect(body, limit: :infinity, pretty: true))
    path
  end

  defp strategy(root, args) do
    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(["strategy" | args], root: root)
    for {:mix_shell, :info, [line]} <- flush(), do: line
  end

  defp flush do
    receive do
      message -> [message | flush()]
    after
      0 -> []
    end
  end

  defp conflicts(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "strategy_conflict"))

  @tag scenario: "coding-loop/FR-2044/S1"
  test "coding-loop/FR-2044/S1 the operator sets a goal through the orchestrator", %{dir: dir} do
    root = repo!(dir, %{})

    strategy(root, ["set", "--operator", "ann", "--file", revision(dir, "ann", %{})])

    assert [entry] = Orchestrator.list(root, kind: "strategy")
    assert entry.key == "strategy:ann:1"
    assert entry.person == "ann"
    assert entry.state == nil
    assert entry.data["operator"] == "ann"
    assert entry.data["tool"] == nil
    assert entry.data["read"] == ["time_to_green_minutes 190 on 2026-12-05"]

    shown = Enum.join(strategy(root, ["show"]), "\n")
    assert shown =~ "ann"
    assert shown =~ "time_to_green_minutes <= 120 by 2026-12-15"

    assert_raise Mix.Error, ~r/cites no figure/, fn ->
      strategy(root, ["set", "--operator", "ann", "--file", revision(dir, "bare", %{read: []})])
    end

    no_date = [%{id: "g", metric: "landings_per_day", target: ">= 3"}]

    assert_raise Mix.Error, ~r/goal g has no date/, fn ->
      strategy(root, [
        "set",
        "--operator",
        "ann",
        "--file",
        revision(dir, "nd", %{goals: no_date})
      ])
    end

    assert [_] = Orchestrator.list(root, kind: "strategy")
  end

  @tag scenario: "coding-loop/FR-2044/S2"
  test "coding-loop/FR-2044/S2 two operators disagree on one product", %{dir: dir} do
    root = repo!(dir, %{})
    ann = revision(dir, "ann", %{priority: ["resher/growth", "resher/infra"]})
    bob = revision(dir, "bob", %{priority: ["resher/infra", "resher/growth"]})

    strategy(root, ["set", "--operator", "ann", "--file", ann])
    strategy(root, ["set", "--operator", "bob", "--file", bob, "--tool", "strategist"])
    strategy(root, ["set", "--operator", "bob", "--file", bob, "--tool", "strategist"])

    keys = root |> Orchestrator.list(kind: "strategy") |> Enum.map(& &1.key) |> Enum.sort()
    assert keys == ["strategy:ann:1", "strategy:bob:1", "strategy:bob:2"]

    bob1 = Enum.find(Orchestrator.list(root, kind: "strategy"), &(&1.key == "strategy:bob:1"))
    assert bob1.data["tool"] == "strategist"
    assert bob1.data["operator"] == "bob"

    assert [item] = conflicts(root)
    assert item.key == "strategy_conflict:resher"
    assert item.addressee == "person"
    assert item.reason =~ "ann puts resher/growth first"
    assert item.reason =~ "bob puts resher/infra first"
  end

  test "equal first entries are no conflict", %{dir: dir} do
    root = repo!(dir, %{})
    ann = revision(dir, "ann", %{priority: ["resher/growth", "resher/infra"]})
    bob = revision(dir, "bob", %{priority: ["resher/growth", "resher/docs"]})

    strategy(root, ["set", "--operator", "ann", "--file", ann])
    strategy(root, ["set", "--operator", "bob", "--file", bob])

    assert conflicts(root) == []
  end
end
