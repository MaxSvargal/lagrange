# protects: coding-loop/FR-1505 a slot outlives no loop: stop returns the stopped loop's slot, and a take returns a slot whose holder ended or whose recorded process is gone, records the returned holder, and never waits on it
defmodule Lagrange.Loop.SlotReleaseTest do
  use Lagrange.Loop.Case

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Slot, Stop}
  alias Lagrange.Loop.Store.Loop

  setup %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()}, config: "[slot_wait_minutes: 1]")

    {:ok, root: root, pool: %{dir: Path.join(dir, "slots"), size: 1, warm: nil}}
  end

  defp holder!(root, pool, owner) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["x"], base: "main", kind: "code", owner: owner},
        action: :start
      )

    {:ok, slot} = Slot.take(pool, loop.id)
    Slot.hold(slot, "999999999")
    {Ash.update!(loop, %{worktree: slot}, action: :place), slot}
  end

  defp clock do
    {:ok, now} = Elixir.Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Elixir.Agent.get(now, & &1) end,
      sleep: fn ms -> Elixir.Agent.update(now, &(&1 + ms)) end
    ]
  end

  defp next_run(root, pool) do
    with_io(fn ->
      {{:ok, _outcome, loop}, _} = run_loop(root, ["c"], [], slots: pool, slot_waits: clock())
      loop
    end)
  end

  defp assert_took(loop, pool) do
    assert events(loop, "slot_wait") == []
    assert events(loop, "slot_timeout") == []
    assert Ash.get!(Loop, loop.id).worktree == Slot.path(pool, 1)
  end

  @tag scenario: "coding-loop/FR-1505/S1"
  test "a stopped loop's slot is free for the next run", %{root: root, pool: pool} do
    port = Port.open({:spawn_executable, System.find_executable("sleep")}, args: ["60"])
    {:os_pid, pid} = Port.info(port, :os_pid)
    {holder, slot} = holder!(root, pool, to_string(pid))

    assert {:ok, _} = Stop.run(root, holder.id, timeout: 5_000)
    refute File.exists?(slot <> ".owner")

    {loop, _out} = next_run(root, pool)
    assert_took(loop, pool)
  end

  @tag scenario: "coding-loop/FR-1505/S2"
  test "a slot whose holder ended is returned and taken", %{root: root, pool: pool} do
    {holder, slot} = holder!(root, pool, System.pid())
    Ash.update!(holder, %{outcome: :failed}, action: :finish)

    {loop, _out} = next_run(root, pool)
    assert_took(loop, pool)
    assert [returned] = events(loop, "slot_reclaimed")
    assert returned.data["loop"] == holder.id
    assert returned.data["slot"] == slot
    assert returned.data["outcome"] == "failed"
  end

  @tag scenario: "coding-loop/FR-1505/S3"
  test "a slot whose holder's process is gone is returned and taken", %{root: root, pool: pool} do
    {holder, _slot} = holder!(root, pool, "999999999")

    {loop, out} = next_run(root, pool)
    assert_took(loop, pool)
    assert [returned] = events(loop, "slot_reclaimed")
    assert returned.data["loop"] == holder.id
    assert returned.data["outcome"] == "running"
    refute out =~ String.slice(holder.id, 0, 8)
  end
end
