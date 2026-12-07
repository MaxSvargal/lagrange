defmodule Lagrange.Loop.WithdrawTest do
  # protects: an ask parked before the picker learned to skip its task
  # leaves the inbox with the skip reason, and the task is picked again
  # once the reason clears.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Status, Tasks}
  alias Lagrange.Loop.Store.TaskRun

  defp parked!(root, task) do
    loop = parked_loop!(root, "c")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: "loop/c/x"},
        action: :start
      )

    Ash.update!(run, %{ask: "blocked: task #{task}: needs a person"}, action: :park)
  end

  defp asks(root), do: for(e <- Inbox.entries(root, []), e.kind == "ask", do: e.task)

  @tag scenario: "coding-loop/FR-248/S1"
  test "coding-loop/FR-248/S1 an ask on an attended task is withdrawn with its reason, once",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 (attended, {person: machine}) Sign in", "1.2 Build it"])}
      })

    stale = parked!(root, "1.1")
    live = parked!(root, "1.2")
    assert asks(root) == ["1.1", "1.2"]

    assert [%{id: id, state: :failed, ask: "withdrawn: attended" <> _}] =
             Inbox.withdraw(root, root)

    assert id == stale.id
    assert Ash.get!(TaskRun, live.id).state == :waiting
    assert asks(root) == ["1.2"]
    assert Status.report(root) =~ "c 1.1: attended"
    assert Inbox.withdraw(root, root) == []
  end

  @tag scenario: "coding-loop/FR-248/S2"
  test "coding-loop/FR-248/S2 an ask waiting on an unlanded change is withdrawn, and the task is picked once it lands",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 After `x` lands, wire it in"])},
        "x" => %{tasks: tasks(["1.1 Other"])}
      })

    parked!(root, "1.1")

    assert [%{ask: "withdrawn: waits for x to land" <> _}] = Inbox.withdraw(root, root)
    assert asks(root) == []

    File.rm_rf!(Path.join([root, "openspec", "changes", "x"]))
    assert {[%{id: "1.1"}], []} = Tasks.pick(root, "c")
  end

  @tag scenario: "coding-loop/FR-2233/S1"
  test "coding-loop/FR-2233/S1 the withdraw reads the roadmap it is given", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build it", "1.2 Wire it"])}})
    parked!(root, "1.1")
    parked!(root, "1.2")

    assert Inbox.withdraw(root, root) == []

    roadmap = %{
      changes: [%{id: "c", held: %{"1.1" => ["x"]}, waiting_reasons: %{"x" => "has not landed"}}]
    }

    assert [%{task: "1.1", ask: "withdrawn: held by its dependency x, which has not landed"}] =
             Inbox.withdraw(root, root, roadmap: roadmap)
  end

  @tag scenario: "coding-loop/FR-248/S3"
  test "coding-loop/FR-248/S3 the watch's tick withdraws a stale ask", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 (attended) Sign in"])}})
    run = parked!(root, "1.1")

    tick(root)

    assert %{state: :failed, ask: "withdrawn: attended" <> _} = Ash.get!(TaskRun, run.id)
    assert asks(root) == []
  end
end
