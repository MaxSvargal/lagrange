# protects: coding-loop/FR-879 status, the brief and the console show overdue plan items
defmodule Lagrange.Loop.PlanVisibleTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Orchestrator, PlanItems, StateReporter, Status}

  defp iso(seconds),
    do:
      DateTime.utc_now()
      |> DateTime.add(seconds, :second)
      |> DateTime.truncate(:second)
      |> DateTime.to_iso8601()

  @tag scenario: "coding-loop/FR-879/S1"
  test "an overdue item is shown by status, the brief and the state reporter", %{dir: dir} do
    root =
      repo!(dir, %{"alpha-change" => %{meta: "status: approved\n", tasks: tasks(["1.1 One"])}})

    {:ok, _} = PlanItems.add(root, "p2", due: iso(86_400), bridge: "later", base: "main")

    {:ok, _} =
      PlanItems.add(root, "p1", due: iso(-30 * 60 - 5), starts: "alpha-change", base: "main")

    status = Status.report(root)
    assert status =~ "warning: plan p1 overdue 30 min (change:alpha-change)"
    refute status =~ "plan p2 overdue"

    plan =
      root |> Orchestrator.brief() |> Map.fetch!(:body) |> String.split("plan:\n") |> List.last()

    [first, second | _] = String.split(plan, "\n", trim: true)
    assert first =~ "plan p1" and first =~ "overdue 30 min"
    assert second =~ "plan p2"

    StateReporter.report(root,
      seat: fn -> [] end,
      slots: fn -> 4 end,
      tickets: fn -> [] end,
      host: "h1"
    )

    rows =
      for %{"kind" => "state", "subject" => "loop.plan/p1"} = row <-
            Gatehouse.Events.read(root, with_test: true),
          do: row["data"]

    assert [%{"state" => "overdue", "addressee" => "orchestrator", "status" => "open"}] = rows
  end
end
