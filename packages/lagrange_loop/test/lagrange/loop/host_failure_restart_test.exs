# protects: coding-loop/FR-718 a loop failed on the host restarts at the first steward pass that reads the host green, and a merits failure does not; a watch tick over loop, event and steward_pass rows, which no declaration derives
defmodule Lagrange.Loop.HostFailureRestartTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Repo
  alias Lagrange.Loop.Store.{Event, Loop}

  @t0 ~U[2026-12-01 12:00:00.000000Z]

  defp at!(event, time),
    do: Repo.query!("update events set inserted_at = $1 where seq = $2", [time, event.seq])

  defp minutes(n), do: DateTime.add(@t0, n * 60)

  defp failed!(root, change, events) do
    loop =
      Ash.create!(
        Loop,
        %{
          repo_root: root,
          changes: [change],
          base: "main",
          kind: "code",
          commit: git!(root, ["rev-parse", "HEAD"])
        },
        action: :start
      )

    for {kind, data} <- events do
      Event
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: change, kind: kind, data: data},
        action: :record
      )
      |> at!(@t0)
    end

    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  defp pass!(root, minute, host) do
    Event
    |> Ash.create!(
      %{repo_root: root, kind: "steward_pass", data: %{"outcomes" => %{}, "host" => host}},
      action: :record
    )
    |> at!(minutes(minute))
  end

  @calm %{"cli" => true, "check_host" => true, "load_per_core" => 0.5}

  @tag scenario: "coding-loop/FR-718/S1"
  test "a missing agent CLI waits for the CLI", %{dir: dir} do
    root = repo!(dir, %{"208" => planned()})
    failed!(root, "208", [{"loop_ended", %{"error" => "agent CLI not found on PATH"}}])

    pass!(root, 15, %{@calm | "cli" => false})
    first = tick(root, now: minutes(16))
    assert first.start == []
    assert first.waiting |> List.keyfind("208", 0) |> elem(1) =~ "steward pass"

    pass!(root, 20, @calm)
    assert tick(root, now: minutes(21)).start == [["208"]]
  end

  @tag scenario: "coding-loop/FR-718/S2"
  test "an overload failure waits for a calm host", %{dir: dir} do
    root = repo!(dir, %{"195" => planned()})
    failed!(root, "195", [{"loop_ended", %{"load_per_core" => 2.4}}])

    pass!(root, 5, @calm)
    assert tick(root, now: minutes(6)).start == []

    pass!(root, 10, @calm)
    assert tick(root, now: minutes(11)).start == [["195"]]
  end

  @tag scenario: "coding-loop/FR-718/S3"
  test "a merits failure is not restarted", %{dir: dir} do
    root = repo!(dir, %{"m" => planned()})
    failed!(root, "m", [{"crashed", %{"class" => "change", "error" => "boom"}}])

    pass!(root, 20, @calm)
    assert tick(root, now: minutes(21)).start == []
  end
end
