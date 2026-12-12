# protects: coding-loop/FR-587 a parked loop keeps its uncommitted changes under the run's kept ref and returns its slot, and an answer takes a slot of its own that gc leaves to it through its turn and that goes back however the answer ends; guards: coding-loop/FR-449 and coding-loop/FR-374 gc returns a parked loop's slot after its changes are kept, its branch and run left as they were
defmodule Lagrange.Loop.ParkedSlotTest do
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "sets LAGRANGE_LOOP_HOST and runs `mix lagrange.loop gc` from the fixture repo through File.cd!"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{HostProfile, Limits, Runner, Slot}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[slots: 1]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})

    root =
      repo!(
        dir,
        %{
          "c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])},
          "d" =>
            planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/d.ex` {tokens: 1000}"])})
        },
        config: "[slot_wait_minutes: 1]"
      )

    {:ok, root: root, pool: HostProfile.pool(HostProfile.load!(root))}
  end

  # A loop of `change` in the pool's slot, one task committed on its branch,
  # `lib/c.ex` edited, uncommitted, and a run of it parked on `ask` under its kept ref.
  # The process that took the slot is gone: its hold file is removed.
  defp parked_in_slot!(root, pool, outcome, ask, change \\ "c") do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    branch = "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
    {:ok, slot} = Slot.take(pool, loop.id)
    File.rm!(slot <> ".hold")
    :ok = Slot.switch(root, slot, {:create, branch, "main"})
    write!(slot, "lib/c.ex", "c")
    git!(slot, ["add", "-A"])
    git!(slot, ["commit", "-q", "-m", "c: task 1.1"])
    write!(slot, "lib/c.ex", "wip")
    loop = Ash.update!(loop, %{worktree: slot}, action: :place)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "2.1", branch: branch},
        action: :start
      )

    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/2.1"
    run = Ash.update!(run, %{ask: ask, ref: ref}, action: :park)
    loop = Ash.update!(loop, %{outcome: outcome}, action: :finish)
    %{loop: loop, slot: slot, branch: branch, run: run}
  end

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  defp free_at_base!(root, pool, slot) do
    assert Slot.owner(slot) == nil
    assert git!(slot, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", "main"])
    assert git!(slot, ["branch", "--show-current"]) == ""
    assert {:ok, ^slot} = Slot.take(pool, Ecto.UUID.generate())
  end

  @tag scenario: "coding-loop/FR-587/S1"
  test "a park keeps the changes under the run's ref and returns the slot", %{
    root: root,
    pool: pool
  } do
    {{:ok, :waiting, loop}, _script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}}
        ],
        slots: pool
      )

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    slot = worktree(loop)
    assert Slot.slot?(slot)

    assert git!(root, ["show", run.ref <> ":lib/b.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> run.branch]) != ""
    free_at_base!(root, pool, slot)

    assert [event] = events(loop, "slot_returned")
    assert event.data["slot"] == slot
    assert event.data["run"] == String.slice(run.id, 0, 8)
    assert event.data["ref"] == run.ref
  end

  @tag scenario: "coding-loop/FR-449/S2"
  test "gc keeps an ended loop's parked changes under the run's ref and returns its slot", %{
    root: root,
    pool: pool
  } do
    p = parked_in_slot!(root, pool, :failed, "which key?")

    out = gc(root, [])

    assert out =~ "returned slot #{p.slot} detached at main"
    assert git!(root, ["show", p.run.ref <> ":lib/c.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> p.branch]) != ""
    assert Ash.get!(TaskRun, p.run.id).state == :waiting
    free_at_base!(root, pool, p.slot)
  end

  @tag scenario: "coding-loop/FR-374/S4"
  test "gc lists a parked loop in a slot, keeps its file and frees the slot", %{
    root: root,
    pool: pool
  } do
    p = parked_in_slot!(root, pool, :waiting, "which sku?\nthe rest of the ask")
    short = String.slice(p.run.id, 0, 8)

    out = gc(root, [])

    assert out =~ "parked: run #{short} of loop #{p.loop.id} waits on: which sku? (kept)"
    refute out =~ "the rest of the ask"
    assert git!(root, ["show", p.run.ref <> ":lib/c.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> p.branch]) != ""
    free_at_base!(root, pool, p.slot)
  end

  # A clock the wait's sleeps move: a minute passes in twelve waits of 5 s.
  defp clock do
    {:ok, now} = Elixir.Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Elixir.Agent.get(now, & &1) end,
      sleep: fn ms -> Elixir.Agent.update(now, &(&1 + ms)) end
    ]
  end

  # The loop of S1 parked in `pool`, its slot returned, and the answer's turn
  # reporting where it ran.
  defp parked_and_returned!(root, pool, during \\ fn _req -> :ok end) do
    test = self()

    seen = fn req ->
      during.(req)

      send(
        test,
        {:turn, req.prompt, req.cwd, File.read(Path.join(req.cwd, "lib/b.ex")),
         git!(req.cwd, ["branch", "--show-current"])}
      )
    end

    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
          %{run: seen, write: %{"lib/b.ex" => "b"}}
        ],
        slots: pool
      )

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    {loop, run, script}
  end

  defp other_loop!(root, pool) do
    other =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["y"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    {:ok, slot} = Slot.take(pool, other.id)
    write!(slot, "lib/other.ex", "other")
    {other, slot}
  end

  defp answer(root, run, script, opts) do
    Runner.answer(
      root,
      String.slice(run.id, 0, 8),
      "use the sku",
      [
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn d, _, _, _ -> check(d) end,
        prepare: false
      ] ++ opts
    )
  end

  @tag scenario: "coding-loop/FR-587/S2"
  test "an answer takes a free slot, not the one another loop now holds", %{
    root: root,
    pool: pool
  } do
    pool = %{pool | size: 2}
    {loop, run, script} = parked_and_returned!(root, pool)
    {other, held} = other_loop!(root, pool)
    head = git!(held, ["rev-parse", "HEAD"])
    free = Path.join(pool.dir, "2")
    assert held == worktree(loop)

    assert {:ok, :converged} = answer(root, run, script, slots: pool)

    assert_received {:turn, prompt, ^free, {:ok, "wip"}, branch}
    assert prompt =~ "use the sku"
    assert branch == run.branch
    assert Ash.get!(Loop, loop.id).worktree == free
    assert [event] = events(loop, "worktree_restored")
    assert %{"source" => "branch", "worktree" => ^free} = event.data
    assert Slot.owner(free) == nil

    assert Slot.owner(held) == other.id
    assert File.read!(Path.join(held, "lib/other.ex")) == "other"
    assert git!(held, ["rev-parse", "HEAD"]) == head
  end

  # The loop stays ended (`waiting`) while its answer runs, so gc must not
  # take back the slot the answer took.
  test "gc during an answer's turn leaves the slot the answer took", %{root: root, pool: pool} do
    test = self()

    during = fn req ->
      gc(root, [])

      send(
        test,
        {:owner_after_gc, Slot.owner(req.cwd), File.read(Path.join(req.cwd, "lib/b.ex"))}
      )
    end

    {loop, run, script} = parked_and_returned!(root, pool, during)

    assert {:ok, :converged} = answer(root, run, script, slots: pool)

    assert_received {:owner_after_gc, owner, {:ok, "wip"}}
    assert owner == loop.id
  end

  @tag scenario: "coding-loop/FR-587/S3"
  test "an answer into a full pool waits out its minute and keeps the answer", %{
    root: root,
    pool: pool
  } do
    {loop, run, script} = parked_and_returned!(root, pool)
    {_other, held} = other_loop!(root, pool)

    assert {:error, text} = answer(root, run, script, slots: pool, slot_waits: clock())

    assert text =~ "no free slot of #{pool.dir}"
    refute_received {:turn, _, _, _, _}
    assert %{state: :waiting, ask: ask} = Ash.get!(TaskRun, run.id)
    assert ask == run.ask
    assert [event] = events(loop, "answer_slot_timeout")
    assert event.data["answer"] == "use the sku"
    assert event.data["run"] == String.slice(run.id, 0, 8)

    Slot.return(held, "main")

    assert {:ok, :converged} = answer(root, run, script, slots: pool)
    assert_received {:turn, _prompt, ^held, {:ok, "wip"}, _branch}
  end

  # A pool of 2 slots, each still held by a parked loop whose process is gone,
  # and a startable change.
  test "a pool held by parked loops starts a change, and an answer takes a slot back", %{
    root: root,
    pool: pool
  } do
    Limits.set_turns(2)
    pool = %{pool | size: 2}
    {loop, run, script} = parked_and_returned!(root, pool)
    {:ok, first} = Slot.take(pool, loop.id)
    File.rm!(first <> ".hold")
    other = parked_in_slot!(root, pool, :waiting, "which key?", "y")
    assert [_, _] = Slot.held(pool.dir)

    tick(root, slots: pool)

    assert_received {:started, "code", ["d"], _}
    assert Slot.held(pool.dir) == []
    assert git!(root, ["show", other.run.ref <> ":lib/c.ex"]) == "wip"

    assert {:ok, :converged} = answer(root, run, script, slots: pool)

    assert_received {:turn, _prompt, cwd, {:ok, "wip"}, branch}
    assert Slot.slot?(cwd)
    assert branch == run.branch
    assert Ash.get!(Loop, loop.id).worktree == cwd
    assert Slot.held(pool.dir) == []
  end

  # The answer runs in a process that outlives it, as a loop delivering a
  # recorded answer before its own tasks does, so gc leaves a slot its hold names.
  test "an answer that fails after taking a slot gives the slot back", %{root: root, pool: pool} do
    {_loop, run, script} = parked_and_returned!(root, pool)
    edit = Path.join(Path.dirname(root), "edit")
    git!(root, ["worktree", "add", "-q", edit, run.branch])
    write!(edit, "openspec/changes/c/tasks.md", tasks(["2.1 Edit `lib/a.ex`"]))
    git!(edit, ["commit", "-qam", "c: drop 2.2"])
    git!(root, ["worktree", "remove", "--force", edit])

    assert {:error, _} = answer(root, run, script, slots: pool)

    refute_received {:turn, _, _, _, _}
    assert Slot.held(pool.dir) == []
    assert Ash.get!(TaskRun, run.id).state == :waiting
  end
end
