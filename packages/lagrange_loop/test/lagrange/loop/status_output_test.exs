defmodule Lagrange.Loop.StatusOutputTest do
  # protects: coding-loop/FR-579 status prints the repository's task
  # commits over its output window.
  @moduledoc """
  On 2026-11-19 status said the loops were running while no task had
  committed for days.
  """
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.{HostProfile, Repo, Status}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp event!(root, kind, data, minutes_ago) do
    loop =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.read_first!()

    e =
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: "c", kind: kind, data: data},
        action: :record
      )

    at = DateTime.add(DateTime.utc_now(), -minutes_ago * 60)
    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  @tag scenario: "coding-loop/FR-579/S1"
  test "the output line", %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned("status: draft\n")}, config: "[health: [output_minutes: 120]]")

    Loop
    |> Ash.create!(%{repo_root: root, changes: ["c"], base: "main", kind: "code"}, action: :start)
    |> Ash.update!(%{outcome: :converged}, action: :finish)

    for {m, n} <- Enum.with_index([20, 70, 100, 110], 1),
        do: event!(root, "closed", %{"task" => "1.#{n}", "commit" => "c0ffee#{n}"}, m)

    for n <- 1..9, do: event!(root, "turn", %{"edited" => true}, 10 * n)
    for n <- 1..5, do: event!(root, "task_started", %{"task" => "1.#{n}"}, 15 * n)
    event!(root, "turn", %{"edited" => false}, 5)

    assert [line] =
             root
             |> Status.report()
             |> String.split("\n")
             |> Enum.filter(&String.starts_with?(&1, "output:"))

    assert line ==
             "output: 1 task commits in 1 h, 2.0/h over 120 min; 9 edited turns, 5 task starts; last task commit 20 min ago"

    assert %{
             "last_hour" => 1,
             "per_hour" => 2.0,
             "edited" => 9,
             "starts" => 5,
             "last_commit_minutes" => 20
           } = Status.json(root, HostProfile.load!(root))["output"]
  end
end
