defmodule Lagrange.Loop.HostIdleTest do
  # protects: coding-loop/FR-431 a host idle while prioritized work waits on asks
  # opens one item, which names the top cause and closes when the host moves.
  use Lagrange.Loop.Case,
    async: false,
    reason: "captures the standard error of the whole VM and sets the loop database's limit"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Config, Decide, Inbox, Limits}
  alias Lagrange.Loop.Store.{Event, Item, Loop, LoopMove, TaskRun}

  @approved "status: approved\n"
  @prioritized "status: approved\npriority: 5\n"

  defp changes(names, meta \\ @prioritized), do: Map.new(names, &{&1, planned(meta)})

  defp overflow(change, n),
    do:
      "change #{change} task #{n}.1 needs #{1000 + n * 37} tokens more than its budget; split it?"

  defp loop!(root, change) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
      action: :start
    )
  end

  # A run of `change` that waits on `ask`, its loop ended as a parked one's is.
  # A change a live loop holds parks on that loop (`coding-loop/FR-293`).
  defp parked!(root, change, task, ask) do
    loop =
      case LoopMove.holding(root, [change]) do
        [{_, held, _}] -> held
        [] -> loop!(root, change)
      end

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: task,
          branch: "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
        },
        action: :start
      )

    if loop.outcome != :waiting, do: Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    run = Ash.update!(run, %{ask: ask}, action: :park)
    Inbox.raised(run)
    run
  end

  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60)

  # One tick `minutes` from now on a host of 16 cores: `{decision, warnings}`.
  defp idle_tick(root, minutes, opts) do
    err =
      capture_io(:stderr, fn ->
        send(self(), {:tick, tick(root, [now: later(minutes), cores: 16] ++ opts)})
      end)

    assert_received {:tick, _decision}
    err |> String.split("\n") |> Enum.filter(&(&1 =~ "warning:" and &1 =~ "load"))
  end

  defp idle(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "host_idle"))

  # The recommendation the newest run of the cause recorded with its ask.
  defp recommend!(root, run, text) do
    item = Enum.find(Inbox.items(root), &(&1.kind == "raised" and &1.change == run.change))
    Ash.update!(item, %{data: Map.put(item.data, "recommended", text)}, action: :fold)
  end

  @tag scenario: "coding-loop/FR-431/S1"
  test "the 2026-11-14 host", %{dir: dir} do
    :ok = Limits.set_turns(16)
    names = for i <- 1..12, do: "alpha-#{<<?a + i>>}"
    busy = for i <- 1..3, do: "busy-#{<<?a + i>>}"
    root = repo!(dir, Map.merge(changes(names), changes(busy, @approved)))
    Enum.each(busy, &loop!(root, &1))

    runs =
      for i <- 1..47 do
        change = Enum.at(names, rem(i, 12))
        parked!(root, change, "#{i}.1", overflow(change, i))
      end

    recommend!(root, List.last(runs), "continue")

    assert [] = idle_tick(root, 45, load: 5.0)
    assert [item] = idle(root)
    assert item.addressee == "orchestrator"

    assert [_, id, shape] =
             Regex.run(
               ~r/\Ahost idle: 12 changes parked on asks, top cause ([0-9a-f]{8}) (.+) \(47 asks\)\z/,
               item.reason
             )

    assert item.data["cause"] == id
    assert shape =~ "change CHANGE task TASK needs N tokens"
    assert byte_size(shape) <= 80
    assert item.data["recommended"] == "continue"
    assert item.key == "host_idle:" <> root
  end

  @tag scenario: "coding-loop/FR-431/S2"
  test "a busy host opens nothing", %{dir: dir} do
    :ok = Limits.set_turns(16)
    busy = for i <- 1..12, do: "busy-#{<<?a + i>>}"
    root = repo!(dir, Map.merge(changes(["parked"]), changes(busy, @approved)))
    Enum.each(busy, &loop!(root, &1))
    parked!(root, "parked", "1.1", "which table holds the price?")

    idle_tick(root, 45, load: 4.0)
    assert idle(root) == []

    # The other share alone keeps it closed too: 12 of 16 cores loaded, nothing live.
    quiet = repo!(Path.join(dir, "quiet"), changes(["parked"]))
    parked!(quiet, "parked", "1.1", "which table holds the price?")
    idle_tick(quiet, 45, load: 12.0)
    assert idle(quiet) == []
  end

  @tag scenario: "coding-loop/FR-431/S3"
  test "below the parked threshold, and unprioritized work", %{dir: dir} do
    :ok = Limits.set_turns(16)
    root = repo!(dir, Map.merge(changes(["first"]), changes(["other"], @approved)))
    old = parked!(root, "other", "1.1", "an unprioritized question?")
    backdate!(old, 180)
    # The change's older ask decides its parked time, not its newest.
    parked!(root, "first", "1.1", "which table holds the price?")
    newest = parked!(root, "first", "1.2", "which route shows it?")
    backdate!(newest, -10)

    idle_tick(root, 29, load: 2.0)
    assert idle(root) == []

    idle_tick(root, 31, load: 2.0)
    assert [item] = idle(root)
    assert item.reason =~ "host idle: 1 changes parked"
  end

  test "the parked time counts from the run's park, not its start", %{dir: dir} do
    :ok = Limits.set_turns(16)
    root = repo!(dir, changes(["first"]))
    run = parked!(root, "first", "1.1", "which table holds the price?")
    backdate!(run, 120)

    Ash.create!(
      Event,
      %{
        repo_root: root,
        task_run_id: run.id,
        kind: "verdict",
        data: %{"verdict" => "waiting"}
      },
      action: :record
    )

    idle_tick(root, 29, load: 2.0)
    assert idle(root) == []
    idle_tick(root, 31, load: 2.0)
    assert [_] = idle(root)
  end

  @tag scenario: "coding-loop/FR-431/S4"
  test "one item, revised, then closed", %{dir: dir} do
    :ok = Limits.set_turns(16)
    names = ~w(first second third)
    root = repo!(dir, changes(names))

    runs =
      for {n, i} <- Enum.with_index(~w(first second), 1),
          do: parked!(root, n, "1.1", overflow(n, i))

    idle_tick(root, 45, load: 2.0)
    assert [%{id: id, reason: "host idle: 2 changes" <> _}] = idle(root)

    third = parked!(root, "third", "1.1", overflow("third", 3))

    for minutes <- [46, 47] do
      idle_tick(root, minutes, load: 2.0)
      assert [%{id: ^id, reason: reason}] = idle(root)
      assert reason =~ "host idle: 3 changes"
      assert reason =~ "(3 asks)"
    end

    for run <- runs ++ [third],
        do: {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "split")

    idle_tick(root, 48, load: 2.0)
    assert idle(root) == []
    assert %{closed_at: %DateTime{}} = Ash.get!(Item, id)
  end

  @tag scenario: "coding-loop/FR-431/S5"
  test "an unreadable load", %{dir: dir} do
    :ok = Limits.set_turns(16)
    root = repo!(dir, changes(["first"]))
    parked!(root, "first", "1.1", "which table holds the price?")

    assert [warning] = Enum.flat_map([60, 61, 62], &idle_tick(root, &1, load: nil))
    assert warning =~ "load"
    assert [_] = idle(root)
  end

  test "parked_minutes: nil opens no item", %{dir: dir} do
    root = repo!(dir, changes(["first"]), config: "[health: [parked_minutes: nil]]")
    parked!(root, "first", "1.1", "which table holds the price?")

    idle_tick(root, 600, load: 0.0)
    assert idle(root) == []
  end

  test "health: holds the thresholds of the idle host" do
    assert Config.validate([])[:health][:idle_use] == 0.5
    assert Config.validate([])[:health][:parked_minutes] == 30
    assert Config.validate(health: [parked_minutes: nil])[:health][:parked_minutes] == nil

    for bad <- [-0.1, "half", nil] do
      assert_raise ArgumentError, ~r/idle_use/, fn ->
        Config.validate(health: [idle_use: bad])
      end
    end
  end

  test "the host's load is read" do
    assert is_float(Limits.load())
    assert Limits.load(loadavg: "/nonexistent", path: "/nonexistent") == nil
  end

  defp backdate!(run, minutes) do
    Lagrange.Loop.Repo.query!("update task_runs set inserted_at = $1 where id = $2", [
      later(-minutes),
      Ecto.UUID.dump!(run.id)
    ])
  end
end
