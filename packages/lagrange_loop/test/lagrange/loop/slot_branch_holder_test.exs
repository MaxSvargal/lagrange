# protects: coding-loop/FR-2244 a take of a branch another slot of the pool has checked out takes that slot when it is free and waits while it is held, and coding-loop/FR-2245 a take never reclaims a slot whose taker's process lives, nor stops a process inside it
defmodule Lagrange.Loop.SlotBranchHolderTest do
  use Lagrange.Loop.Case

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Slot, Worktree}
  alias Lagrange.Loop.Store.Loop

  @branch "loop/c/88cd395f"

  setup %{dir: dir} do
    root = repo!(dir, %{"c" => planned()}, config: "[slot_wait_minutes: 1]")
    {:ok, root: root, pool: %{dir: Path.join(dir, "slots"), size: 2, warm: nil}}
  end

  defp clock(on_sleep \\ fn -> :ok end) do
    {:ok, now} = Elixir.Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Elixir.Agent.get(now, & &1) end,
      sleep: fn ms ->
        on_sleep.()
        Elixir.Agent.update(now, &(&1 + ms))
      end
    ]
  end

  defp checkout(root, pool, owner, waits),
    do:
      Worktree.checkout(root, nil, @branch,
        slots: pool,
        owner: owner,
        prepare: false,
        slot_waits: waits
      )

  # Slot 1 on another loop's branch, slot 2 on `@branch` held by `holder`.
  defp branch_in_slot_2!(root, pool, holder) do
    git!(root, ["branch", @branch, "main"])

    assert {:ok, one} =
             Worktree.create(root, nil, "loop/x/other", "main",
               slots: pool,
               owner: "x",
               prepare: false
             )

    assert {:ok, two} =
             Worktree.checkout(root, nil, @branch, slots: pool, owner: holder, prepare: false)

    assert {one, two} == {Slot.path(pool, 1), Slot.path(pool, 2)}
    Slot.return(one, "main")
    {one, two}
  end

  defp head(slot), do: git!(slot, ["branch", "--show-current"])

  @tag scenario: "coding-loop/FR-2244/S1"
  test "a free slot that still has the branch checked out is the one taken",
       %{root: root, pool: pool} do
    {one, two} = branch_in_slot_2!(root, pool, "a")
    File.rm!(two <> ".owner")
    File.rm!(two <> ".hold")

    assert {:ok, ^two} = checkout(root, pool, "b", clock())
    assert head(two) == @branch
    assert Slot.owner(two) == "b"
    assert Slot.owner(one) == nil
  end

  @tag scenario: "coding-loop/FR-2244/S2"
  test "a take waits while a live holder has the branch checked out, and takes it once freed",
       %{root: root, pool: pool} do
    {one, two} = branch_in_slot_2!(root, pool, "a")

    assert {:error, :slot_timeout} =
             checkout(root, pool, "b", clock() ++ [deadline_ms: 60_000])

    assert {head(two), Slot.owner(two), Slot.owner(one)} == {@branch, "a", nil}

    freed = fn -> if Slot.owner(two) == "a", do: Slot.return(two, "main") end
    assert {:ok, slot} = checkout(root, pool, "b", clock(freed) ++ [deadline_ms: 60_000])
    assert head(slot) == @branch
    assert Slot.owner(slot) == "b"
  end

  @tag scenario: "coding-loop/FR-2245/S1"
  test "a take leaves a slot whose ended holder's taker still runs in it", %{root: root} do
    pool = %{dir: Path.join(Path.dirname(root), "slots"), size: 1, warm: nil}

    holder =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["x"], base: "main", kind: "code", owner: "999999999"},
        action: :start
      )

    {:ok, slot} = Slot.take(pool, holder.id)
    :ok = Slot.switch(root, slot, {:create, "loop/x/held", "main"})
    Ash.update!(holder, %{worktree: slot}, action: :place)
    Ash.update!(holder, %{outcome: :failed}, action: :finish)

    agent =
      Port.open({:spawn_executable, System.find_executable("sleep")}, args: ["60"], cd: slot)

    {:os_pid, pid} = Port.info(agent, :os_pid)
    Slot.hold(slot, Integer.to_string(pid))

    capture_io(fn ->
      {{:ok, _outcome, loop}, _} = run_loop(root, ["c"], [], slots: pool, slot_waits: clock())
      send(self(), {:loop, loop})
    end)

    assert_received {:loop, loop}
    assert events(loop, "slot_reclaimed") == []
    assert {Slot.owner(slot), head(slot)} == {holder.id, "loop/x/held"}
    assert {_, 0} = System.cmd("kill", ["-0", Integer.to_string(pid)])
    Port.close(agent)
  end
end
