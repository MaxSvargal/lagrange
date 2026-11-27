defmodule Lagrange.Loop.OrchestratorHostIdleTest do
  # protects: coding-loop/FR-435 the orchestrator brief prints an open
  # host_idle item before every ask and other item.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Orchestrator, Repo}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  defp at!(table, id, at),
    do:
      Repo.query!("update #{table} set inserted_at = $1 where id = $2", [at, Ecto.UUID.dump!(id)])

  @tag scenario: "coding-loop/FR-435/S1"
  test "the brief leads with the idle host", %{dir: dir} do
    root = repo!(dir, %{})

    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/1"},
        action: :start
      )

    run = Ash.update!(run, %{ask: "which table?"}, action: :park)
    at!("task_runs", run.id, ~U[2026-11-14 08:00:00Z])

    item =
      Inbox.open(root, %{
        kind: "host_idle",
        addressee: "orchestrator",
        reason: "host idle: 12 changes parked on asks, top cause 1a2b3c4d shape (47 asks)",
        key: "host_idle:" <> root,
        data: %{"cause" => "1a2b3c4d", "recommended" => "continue"}
      })

    at!("items", item.id, ~U[2026-11-14 11:00:00Z])

    lines = Orchestrator.brief(root).body |> String.split("\n")
    title = Enum.find_index(lines, &String.starts_with?(&1, "waiting (2:"))
    assert [first, second] = Enum.slice(lines, title + 1, 2)

    assert first =~ "host idle: 12 changes parked on asks, top cause 1a2b3c4d shape (47 asks)"
    assert first =~ "recommended: continue"
    assert first =~ "mix lagrange.loop answer --cause 1a2b3c4d TEXT"
    assert second =~ "ask c 1.1"
  end
end
