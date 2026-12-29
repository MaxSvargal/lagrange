# protects: coding-loop/FR-2039 a wait past its 7-day median writes one vitals entry the brief puts first until acted on
defmodule Lagrange.Loop.VitalsWaitTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Orchestrator, Vitals}
  alias Lagrange.Loop.Store.{Event, LedgerEntry, Loop}

  @now ~U[2026-12-05 10:05:00Z]
  @day 86_400

  defp row(kind, minutes, ago_s, exit \\ 0) do
    %{
      "kind" => kind,
      "seconds" => minutes * 60,
      "exit" => exit,
      "load_max" => 1.0,
      "at" => Integer.to_string(DateTime.to_unix(@now) - ago_s),
      "project" => nil
    }
  end

  defp history do
    [
      row("mix prepush", 45, @day),
      row("mix prepush", 50, 2 * @day),
      row("mix prepush", 55, 3 * @day),
      row("mix prepush", 50, 4 * @day),
      row("mix prepush", 1000, 5 * @day),
      row("mix prepush", 5, 9 * @day),
      row("mix prepush", 5, @day, 1),
      row("step:test", 30, @day),
      row("step:test", 32, 2 * @day),
      row("step:compile", 4, @day),
      row("step:compile", 5, 2 * @day)
    ]
  end

  defp seams do
    [
      load: fn -> 4.0 end,
      cpus: 10,
      seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
      history: &history/0,
      gate_status: fn _repo, "R1" -> :running end
    ]
  end

  defp quiet_tick(root, now) do
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end
    tick(root, now: now, start: start, vitals: seams())
  end

  defp fixture(dir) do
    root = repo!(dir, %{})

    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: "lane",
      key: "base-gate",
      state: "running",
      text: "prepush on the base",
      person: "orchestrator",
      data: %{"gate_run" => "R1", "gate" => "mix prepush"},
      inserted_at: DateTime.add(@now, -3 * 3600)
    })

    root
  end

  defp waits(root),
    do: root |> Orchestrator.list(kind: "vitals") |> Enum.filter(&(&1.key =~ ~r/^vitals:wait:/))

  defp first_part(root) do
    [_header, first | _] = String.split(Orchestrator.brief(root, now: @now).body, "\n\n")
    first
  end

  @tag scenario: "coding-loop/FR-2039/S1"
  test "coding-loop/FR-2039/S1 a long prepush writes one entry the brief reads first until acted on",
       %{dir: dir} do
    root = fixture(dir)

    quiet_tick(root, @now)
    quiet_tick(root, DateTime.add(@now, 5 * 60))

    assert [wait] = waits(root)
    assert wait.key == "vitals:wait:gate:R1"
    assert wait.person == "watch"
    assert String.length(wait.text) <= 280
    assert wait.text =~ "R1" and wait.text =~ "step:test"

    w = wait.data["wait"]
    assert w["kind"] == "mix prepush"
    assert w["run"] == "R1"
    assert w["elapsed_s"] == 3 * 3600
    assert w["median_s"] == 50 * 60
    assert w["slowest_step"] == %{"kind" => "step:test", "median_s" => 31 * 60}
    assert wait.data["load_per_core"] == 0.4
    assert wait.data["free_seats"] == 3

    clock =
      Enum.find(
        Orchestrator.list(root, kind: "vitals"),
        &(&1.key == "vitals:2026-12-05T10:00:00Z")
      )

    assert clock.data["longest_wait"]["run"] == "R1"

    first = first_part(root)
    assert first =~ ~r/\Avitals:\n/
    assert first =~ "vitals:wait:gate:R1"

    assert {:ok, acted} = Vitals.acted(root, wait.key, ["a-change"], ["speed-up-the-test-step"])
    assert acted.kind == "vitals_acted"
    assert acted.data["started"] == ["a-change"]
    assert acted.data["drafted"] == ["speed-up-the-test-step"]

    refute first_part(root) =~ "vitals:wait:gate:R1"
    assert {:error, reason} = Vitals.acted(root, "vitals:none", [], [])
    assert reason =~ "no vitals entry"
  end

  @tag scenario: "coding-loop/FR-12303/S4"
  test "the wait of a loop at a check seat is named in its vitals entry", %{dir: dir} do
    root = repo!(dir, %{})
    hours = &DateTime.add(@now, -&1 * 3600)

    loop = fn started, finished ->
      Ash.Seed.seed!(Loop, %{
        repo_root: root,
        changes: ["c"],
        base: "main",
        kind: "code",
        owner: System.pid(),
        inserted_at: started,
        finished_at: finished,
        outcome: finished && :converged
      })
    end

    for n <- 1..3, do: loop.(hours.(24 * n + 1), hours.(24 * n))
    live = loop.(hours.(3), nil)

    Ash.Seed.seed!(Event, %{
      loop_id: live.id,
      repo_root: root,
      kind: "seat_wait",
      data: %{"place" => 3, "reason" => "every seat is busy"},
      inserted_at: DateTime.add(@now, -66 * 60)
    })

    quiet_tick(root, @now)

    assert [wait] = waits(root)
    assert wait.data["wait"]["run"] == live.id
    assert wait.text =~ "it waits for a check seat for 66 min, queued 3 when it began"
  end

  test "a kind with fewer than 3 samples in 7 days triggers nothing", %{dir: dir} do
    root = fixture(dir)
    few = Enum.take(history(), 2)
    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end
    tick(root, now: @now, start: start, vitals: Keyword.put(seams(), :history, fn -> few end))

    assert waits(root) == []
    assert [clock] = Orchestrator.list(root, kind: "vitals")
    assert clock.data["longest_wait"]["median_s"] == nil
  end
end
