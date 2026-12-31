defmodule Lagrange.Loop.BackoffTest do
  # protects: coding-loop/FR-302 a handed-back change whose loops keep
  # failing waits 10 s * 2^(n-1), capped at 5 minutes, before the watch
  # starts it again; status shows the deadline; a person's run does not wait.
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.{Event, Loop}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  # `outcomes`, newest first: one code loop of `c` each, the newest finished `ago`
  # seconds before `now` and handed back, the others 12 hours apart, so the daily
  # ceiling of `coding-loop/FR-570` holds none.
  defp loops!(root, outcomes, ago, now) do
    loops =
      outcomes
      |> Enum.with_index()
      |> Enum.reverse()
      |> Enum.map(fn {outcome, i} ->
        loop =
          Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
            action: :start
          )

        at = DateTime.add(now, -(ago + i * 43_200), :second)
        Ash.update!(loop, %{outcome: outcome}, action: :finish)
        set_finished!(loop, at)
        loop
      end)

    newest = List.last(loops)

    Ash.create!(
      Event,
      %{
        loop_id: newest.id,
        repo_root: root,
        change: "c",
        kind: "handed_back",
        data: %{"by" => "person", "outcome" => "failed"}
      },
      action: :record
    )

    newest
  end

  defp set_finished!(loop, at) do
    Lagrange.Loop.Repo.query!(
      "UPDATE loops SET inserted_at = $1, finished_at = $1 WHERE id = $2",
      [
        at,
        Ecto.UUID.dump!(loop.id)
      ]
    )
  end

  defp started?(decision), do: decision.start == [["c"]]

  @tag scenario: "coding-loop/FR-302/S1"
  test "the wait doubles with each failure", %{dir: dir} do
    root = repo!(dir, @one)
    now = DateTime.utc_now()
    newest = loops!(root, [:failed, :failed, :failed], 30, now)

    refute started?(tick(root, now: now))
    refute_received {:started, _, _, _}

    deadline =
      newest.id |> then(&Ash.get!(Loop, &1).finished_at) |> DateTime.add(40, :second)

    text = Status.report(root)

    assert text =~
             "c: backing off until #{deadline |> DateTime.truncate(:second) |> DateTime.to_iso8601()}"

    assert started?(tick(root, now: DateTime.add(now, 11, :second)))
  end

  @tag scenario: "coding-loop/FR-302/S1"
  test "a loop that ends otherwise ends the row of failures", %{dir: dir} do
    root = repo!(dir, @one)
    now = DateTime.utc_now()
    # Two failures since a converged loop: a wait of 20 s, not 160 s.
    loops!(root, [:failed, :failed, :converged, :failed, :failed, :failed], 25, now)

    assert started?(tick(root, now: now))
  end

  @tag scenario: "coding-loop/FR-302/S2"
  test "the wait is capped at five minutes", %{dir: dir} do
    root = repo!(dir, @one)
    now = DateTime.utc_now()
    loops!(root, List.duplicate(:failed, 10), 301, now)

    assert started?(tick(root, now: now))
  end

  @tag scenario: "coding-loop/FR-302/S3"
  test "a person's run does not wait", %{dir: dir} do
    root = repo!(dir, @one)
    now = DateTime.utc_now()
    loops!(root, List.duplicate(:failed, 6), 100, now)

    out =
      capture_io(fn ->
        assert {{:ok, :converged, _}, _} =
                 run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
      end)

    assert out =~ ~r/c was backing off until \S+; this run skips it/
  end
end
