# protects: coding-loop/FR-586 a loop that finds its pool full records and prints the holders once per holder set, and ends stalled with no worktree at the slot_wait_minutes deadline, a cause that is not the task's own, so the watch starts the change again once a slot is free
defmodule Lagrange.Loop.SlotWaitTest do
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "the watch tick reads the :lagrange_loop application env (:systemctl, :gc_removal) other tests set"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Slot
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  setup %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" =>
            planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex` {tokens: 1000}"])})
        },
        config: "[slot_wait_minutes: 1]"
      )

    pool = %{dir: Path.join(dir, "slots"), size: 2, warm: nil}
    {:ok, root: root, pool: pool}
  end

  defp holder!(root, pool, change) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    {:ok, slot} = Slot.take(pool, loop.id)
    {loop, slot}
  end

  defp parked!(root, loop, ask) do
    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "x", task: "1.1", branch: "loop/x/1"},
        action: :start
      )

    Ash.update!(run, %{ask: ask, ref: "refs/loop/x/1.1"}, action: :park)
  end

  # A clock the wait's sleeps move: a minute passes in twelve waits of 5 s.
  defp clock do
    {:ok, now} = Elixir.Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Elixir.Agent.get(now, & &1) end,
      sleep: fn ms -> Elixir.Agent.update(now, &(&1 + ms)) end
    ]
  end

  defp wait_out(root, pool) do
    with_io(fn ->
      {{:ok, outcome, loop}, _} = run_loop(root, ["c"], [], slots: pool, slot_waits: clock())
      {outcome, loop}
    end)
  end

  defp short(id), do: String.slice(id, 0, 8)

  @tag scenario: "coding-loop/FR-586/S1"
  test "a full pool is named once with its holders and the parked run's ask", %{
    root: root,
    pool: pool
  } do
    {parked, _} = holder!(root, pool, "x")
    run = parked!(root, parked, "which sku?\nthe rest of the ask")
    {running, _} = holder!(root, pool, "y")

    {{_outcome, loop}, out} = wait_out(root, pool)

    assert [event] = events(loop, "slot_wait")
    assert event.data["pool"] == pool.dir
    assert event.data["size"] == 2
    holders = Map.new(event.data["holders"], &{&1["loop"], &1})
    assert holders[parked.id]["run"] == short(run.id)
    assert holders[parked.id]["ask"] == "which sku?"
    assert holders[parked.id]["changes"] == ["x"]
    assert holders[running.id]["outcome"] == "running"
    assert holders[running.id]["run"] == nil

    assert [line] = out |> String.split("\n") |> Enum.filter(&(&1 =~ "waiting for a slot"))
    assert line =~ pool.dir
    assert line =~ short(parked.id)
    assert line =~ short(running.id)
    assert line =~ "run #{short(run.id)}: which sku?"
    refute line =~ "the rest of the ask"
  end

  @tag scenario: "coding-loop/FR-586/S2"
  test "the wait ends stalled at the deadline and the watch starts the change once a slot is free",
       %{root: root, pool: pool} do
    {parked, _} = holder!(root, pool, "x")
    parked!(root, parked, "which sku?")
    {running, slot} = holder!(root, pool, "y")

    {{outcome, loop}, _out} = wait_out(root, pool)

    assert outcome == :stalled
    assert Ash.get!(Loop, loop.id).outcome == :stalled
    assert Ash.get!(Loop, loop.id).worktree == nil
    assert events(loop, "loop_started") == []
    assert [timeout] = events(loop, "slot_timeout")
    assert timeout.data["minutes"] == 1
    assert timeout.data["own"] == false
    assert runs(loop) == []

    # A running loop with no slot is itself a waiting start, so the holder ends too.
    Ash.update!(running, %{outcome: :converged}, action: :finish)
    Slot.return(slot, "main")
    tick(root, slots: pool)
    assert_received {:started, "code", ["c"], _}
  end

  @tag scenario: "coding-loop/FR-586/S3"
  test "a repair whose change is only on its branch waits past the deadline for the slot",
       %{root: root, pool: pool} do
    git!(root, ["checkout", "-q", "-b", "repair/r"])
    files = planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/r.ex` {tokens: 1000}"])})
    for {path, body} <- files, do: write!(root, "openspec/changes/r/#{path}", body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Open r"])
    git!(root, ["checkout", "-q", "main"])

    holder!(root, pool, "x")
    {_running, slot} = holder!(root, pool, "y")
    waits = clock()

    freed = fn ms ->
      waits[:sleep].(ms)
      if waits[:clock].() == 300_000, do: Slot.return(slot, "main")
    end

    with_io(fn ->
      {{:ok, _outcome, loop}, _} =
        run_loop(root, ["r"], [%{write: %{"lib/r.ex" => "done"}}],
          from: %{"r" => "repair/r"},
          slots: pool,
          slot_waits: Keyword.put(waits, :sleep, freed)
        )

      assert events(loop, "slot_timeout") == []
      assert [%{data: %{"waited_ms" => ms}}] = events(loop, "slot_taken")
      assert ms >= 300_000
    end)
  end
end
