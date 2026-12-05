# protects: coding-loop/FR-878 a plan item late past its window reaches the person
defmodule Lagrange.Loop.PlanEscalateTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Inbox, PlanItems, Status}
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-11-25 02:01:00Z]

  defp fixture(dir, on_wait) do
    config =
      case on_wait do
        nil -> "[plan: [escalate_minutes: 60]]"
        file -> "[on_wait: \"cat >> #{file}; echo >> #{file}\", plan: [escalate_minutes: 60]]"
      end

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    {:ok, _} = PlanItems.add(root, "p1", due: "2026-11-25T01:00:00Z", bridge: "rotate the key")
    root
  end

  defp recorded(root, kind) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == ^kind)
    |> Ash.read!()
  end

  defp sent(file) do
    case File.read(file) do
      {:ok, text} ->
        text |> String.split("\n", trim: true) |> Enum.reject(&(&1 =~ ~s("kind":"digest")))

      {:error, _} ->
        []
    end
  end

  defp item(root), do: Enum.find(Inbox.items(root), &(&1.key == "plan:p1"))

  @tag scenario: "coding-loop/FR-878/S1"
  @tag env: %{"LAGRANGE_REACT_ALERT" => nil}
  test "a late item is sent to the person once", %{dir: dir} do
    file = Path.join(dir, "sent.txt")
    root = fixture(dir, file)

    tick(root, now: @now)
    tick(root, now: DateTime.add(@now, 60, :second))

    assert [line] = sent(file)
    assert line =~ "p1"
    assert line =~ "rotate the key"
    assert item(root).addressee == "person"
    assert [%{data: %{"item" => "p1"}}] = recorded(root, "plan_escalated")
    assert recorded(root, "alert_unrouted") == []
  end

  @tag scenario: "coding-loop/FR-878/S1"
  test "an item inside its window stays with the orchestrator", %{dir: dir} do
    file = Path.join(dir, "sent.txt")
    root = fixture(dir, file)

    tick(root, now: DateTime.add(@now, -3 * 60, :second))

    assert item(root).addressee == "orchestrator"
    assert sent(file) == []
    assert recorded(root, "plan_escalated") == []
  end

  @tag scenario: "coding-loop/FR-878/S2"
  @tag env: %{"LAGRANGE_REACT_ALERT" => nil}
  test "a host with no channel says so", %{dir: dir} do
    root = fixture(dir, nil)

    tick(root, now: @now)
    tick(root, now: DateTime.add(@now, 60, :second))

    assert [%{data: %{"item" => "p1"}}] = recorded(root, "alert_unrouted")

    assert Status.report(root) =~ ~r/^warning: plan p1 .*reached no one/m
  end

  @tag scenario: "coding-loop/FR-878/S2"
  test "a host with an alert command is routed", %{dir: dir} do
    script = Path.join(dir, "alert.sh")
    sent = Path.join(dir, "alerted.txt")
    File.write!(script, "#!/bin/sh\necho \"$@\" >> #{sent}\n")
    File.chmod!(script, 0o755)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_REACT_ALERT" => script})
    root = fixture(dir, nil)

    tick(root, now: @now)

    assert recorded(root, "alert_unrouted") == []
    assert File.read!(sent) =~ "plan:p1"
  end
end
