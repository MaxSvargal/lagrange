defmodule Lagrange.Loop.WatchEndsDeadRunsTest do
  # protects: coding-loop/FR-1992, coding-loop/FR-1993, coding-loop/FR-2046, coding-loop/FR-12500 and
  # coding-loop/FR-2047, a run whose unit is gone ends, keeps its work and
  # frees its slot; a live run silent past the silence bound with no agent
  # ends even under the load hold; each such end opens one orchestrator item
  # naming the run and why; a slot that is no git worktree is set aside with
  # its files, freed and alerted, and the other slots still return.
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.{Lock, Store}
  alias Lagrange.Loop.{Config, Gc, Slot, Watch, Worktree}
  alias Lagrange.Loop.Store.{Event, Hold, Item, Loop, LoopMove, TaskRun}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/a.ex`"])})}

  # A systemctl that reports each unit in `active` as an active run unit with
  # one control group, every other unit inactive, and records every call.
  defp systemctl!(dir, active) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    calls = Path.join(dir, "calls")
    listed = Path.join(dir, "units")
    File.write!(listed, Enum.map_join(active, "", &"#{&1}.service loaded active running run\n"))

    states =
      Enum.map_join(active, "", fn unit -> "    *#{unit}*) echo active ;;\n" end)

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    echo "systemctl $*" >> #{calls}
    case "$*" in
      *list-units*) cat #{listed} ;;
      *ControlGroup*) echo /unit.slice ;;
      *ActiveState*)
        case "$*" in
    #{states}      *) echo inactive ;;
        esac ;;
    esac
    """)

    File.write!(Path.join(bin, "journalctl"), "#!/bin/sh\nexit 0\n")
    for f <- ~w(systemctl journalctl), do: File.chmod!(Path.join(bin, f), 0o755)
    %{bin: bin, calls: calls}
  end

  defp cgroup!(dir, pids) do
    cgroups = Path.join(dir, "cgroups")
    File.mkdir_p!(Path.join(cgroups, "unit.slice"))
    File.write!(Path.join([cgroups, "unit.slice", "cgroup.procs"]), Enum.join(pids, "\n"))
    cgroups
  end

  defp calls(%{calls: calls}),
    do: if(File.exists?(calls), do: File.read!(calls) |> String.split("\n", trim: true), else: [])

  # A live code loop of `c` run by its unit, holding slot 1 of `pool` as a
  # worktree on the run's branch with an uncommitted `lib/a.ex`, and its open
  # task run.
  defp holder!(root, pool) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    short = String.slice(loop.id, 0, 8)
    unit = "lagrange-loop-" <> short
    branch = Worktree.branch("c", short)
    {:ok, slot} = Slot.take(pool, loop.id)
    File.rm!(slot <> ".hold")
    git!(root, ["worktree", "add", "-q", "-b", branch, slot, "main"])
    loop = Ash.update!(loop, %{worktree: slot, owner: unit}, action: :place)
    write!(slot, "lib/a.ex", "half done")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    %{loop: loop, unit: unit, slot: slot, run: run}
  end

  defp pool(dir), do: %{dir: Path.join(dir, "slots"), size: 1, warm: nil}

  defp items(kind), do: for(i <- Ash.read!(Item), i.kind == kind, is_nil(i.closed_at), do: i)

  defp load_hold! do
    Ash.create!(
      Hold,
      %{target: "load:/turns", reason: "load 9.0 over 2.0", by: "loop", lifts: "itself"},
      action: :place
    )
  end

  # Paused, so the tick starts nothing of its own.
  defp paused!(root) do
    Ash.create!(
      Hold,
      %{repo_root: root, target: "all", reason: "test", by: "person", lifts: "resume"},
      action: :place
    )
  end

  describe "a run whose unit is gone" do
    @tag scenario: "coding-loop/FR-1992/S1"
    test "ends, keeps its work under its ref and frees its slot in one tick", %{dir: dir} do
      root = repo!(dir, @one)
      pool = pool(dir)
      %{loop: loop, slot: slot, run: run} = holder!(root, pool)
      stub = systemctl!(dir, [])
      paused!(root)

      decision = tick(root, path: stub.bin, slots: pool)

      ended = Ash.get!(Loop, loop.id)
      assert ended.outcome == :failed
      assert ended.finished_at
      assert [_] = events(loop, "orphaned")

      parked = Ash.get!(TaskRun, run.id)
      assert parked.state == :waiting
      assert git!(root, ["show", parked.ref <> ":lib/a.ex"]) == "half done"

      assert Slot.owner(slot) == nil
      assert %{free: 1, running: 0} = Watch.slots(pool)
      refute Enum.any?(decision.waiting, fn {_, why} -> why =~ "no free slot" end)
    end

    @tag scenario: "coding-loop/FR-1992/S1"
    test "is not told from a systemctl that gives no answer", %{dir: dir} do
      root = repo!(dir, @one)
      pool = pool(dir)
      %{loop: loop, slot: slot} = holder!(root, pool)
      stub = systemctl!(dir, [])
      answering = File.read!(Path.join(stub.bin, "systemctl"))

      File.write!(
        Path.join(stub.bin, "systemctl"),
        "#!/bin/sh\necho 'Failed to connect to bus: Connection timed out' >&2\nexit 1\n"
      )

      paused!(root)
      tick(root, path: stub.bin, slots: pool)

      assert Ash.get!(Loop, loop.id).outcome == nil
      assert events(loop, "orphaned") == []
      assert items("run_ended") == []
      assert Slot.owner(slot)

      File.write!(Path.join(stub.bin, "systemctl"), answering)
      tick(root, path: stub.bin, slots: pool)

      assert Ash.get!(Loop, loop.id).outcome == :failed
    end
  end

  describe "a live run with no progress" do
    @tag scenario: "coding-loop/FR-1993/S1"
    test "ends past the silence bound while the load hold stands", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: -1]")
      pool = pool(dir)
      %{loop: loop, unit: unit, slot: slot, run: run} = holder!(root, pool)
      stub = systemctl!(dir, [unit])
      load_hold!()
      paused!(root)

      tick(root, start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, []))

      assert "systemctl --user stop #{unit}" in calls(stub)
      assert [%{data: %{"reason" => reason}}] = events(loop, "unit_stopped")
      assert reason =~ "over the silence bound"
      assert reason =~ "load hold"
      assert Ash.get!(Loop, loop.id).outcome == :failed
      assert [_] = events(loop, "orphaned")
      assert %{state: :waiting} = Ash.get!(TaskRun, run.id)
      assert Slot.owner(slot) == nil
      assert [item] = items("run_ended")
      assert item.key == "run_ended:c"
      assert item.reason =~ "over the silence bound"
    end

    @tag scenario: "coding-loop/FR-10474/S2"
    test "is left alone past every bound while another branch lands before its own", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: -1]")
      pool = pool(dir)
      %{loop: loop, slot: slot, unit: unit, run: run} = holder!(root, pool)
      stub = systemctl!(dir, [unit])
      paused!(root)
      beat = [start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, [])]

      {:ok, _} = Queue.enqueue(slot, run.branch, change: "c", lane: slot, owner: true)
      {:ok, lock} = Lock.take(Store.dir(root))
      lock = Lock.heartbeat(Store.dir(root), lock, %{"branch" => "loop/other/12345678"})
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == nil

      Lock.heartbeat(Store.dir(root), lock, %{"branch" => run.branch})
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == :failed
    end

    # A run silent past the turn bound whose branch is queued by this process.
    defp landing!(dir, silent_stop_after) do
      root =
        repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: #{silent_stop_after}]")

      pool = pool(dir)
      %{loop: loop, unit: unit, slot: slot, run: run} = holder!(root, pool)
      stub = systemctl!(dir, [unit])
      paused!(root)
      {:ok, entry} = Queue.enqueue(slot, run.branch, change: "c", lane: slot, owner: true)
      beat = [start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, [])]
      %{root: root, loop: loop, beat: beat, entry: entry}
    end

    @tag scenario: "coding-loop/FR-12500/S1"
    test "is left alone past the turn bound while its own landing lives", %{dir: dir} do
      %{root: root, loop: loop, beat: beat} = landing!(dir, 3600)

      # Waiting between two tries, no lander holds the queue.
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == nil

      {:ok, lock} = Lock.take(Store.dir(root))
      Lock.heartbeat(Store.dir(root), lock, %{"branch" => hd(Queue.queue(root))["branch"]})
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == nil
      assert items("run_ended") == []
    end

    @tag scenario: "coding-loop/FR-12500/S2"
    test "ends past the silence bound though its own landing lives", %{dir: dir} do
      %{root: root, loop: loop, beat: beat} = landing!(dir, -1)

      tick(root, beat)

      assert Ash.get!(Loop, loop.id).outcome == :failed
      assert [%{data: %{"reason" => reason}}] = events(loop, "unit_stopped")
      assert reason =~ "over the silence bound"
    end

    @tag scenario: "coding-loop/FR-12500/S3"
    test "ends at the turn bound when the process that queued it is gone", %{dir: dir} do
      %{root: root, loop: loop, beat: beat, entry: entry} = landing!(dir, 3600)
      Store.replace(Store.dir(root), %{entry | "owner" => %{"pid" => "999999", "started" => "x"}})

      tick(root, beat)

      assert Ash.get!(Loop, loop.id).outcome == :failed
    end

    @tag scenario: "coding-loop/FR-12500/S3"
    test "ends at the turn bound when only another run is queued", %{dir: dir} do
      %{root: root, loop: loop, beat: beat, entry: entry} = landing!(dir, 3600)
      Store.replace(Store.dir(root), %{entry | "branch" => "loop/other/12345678"})

      tick(root, beat)

      assert Ash.get!(Loop, loop.id).outcome == :failed
    end

    @tag scenario: "coding-loop/FR-1993/S2"
    test "is left alone past the silence bound while its usage-limit wait is ahead", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: -1]")
      pool = pool(dir)
      %{loop: loop, unit: unit} = holder!(root, pool)
      until = DateTime.utc_now() |> DateTime.add(3600) |> DateTime.to_iso8601()

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          kind: "turn_waiting",
          data: %{"limit_until" => until}
        },
        action: :record
      )

      stub = systemctl!(dir, [unit])
      load_hold!()
      paused!(root)

      tick(root, start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, []))

      assert Enum.any?(calls(stub), &(&1 =~ "list-units"))
      refute "systemctl --user stop #{unit}" in calls(stub)
      assert Ash.get!(Loop, loop.id).outcome == nil
      assert items("run_ended") == []
    end

    @tag scenario: "coding-loop/FR-10474/S1"
    test "is left alone past the turn bound while its task waits in the land queue", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: 3600]")
      pool = pool(dir)
      %{loop: loop, unit: unit} = holder!(root, pool)
      stub = systemctl!(dir, [unit])
      paused!(root)
      beat = [start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, [])]
      event = &Ash.create!(Event, %{loop_id: loop.id, repo_root: root, kind: &1}, action: :record)

      event.("task_land_queued")
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == nil

      event.("task_landed")
      tick(root, beat)
      assert Ash.get!(Loop, loop.id).outcome == :failed
    end

    @tag scenario: "coding-loop/FR-1993/S2"
    test "is left alone under the load hold inside the silence bound", %{dir: dir} do
      root = repo!(dir, @one, config: "[limit_wait: -1, silent_stop_after: 3600]")
      pool = pool(dir)
      %{loop: loop, unit: unit} = holder!(root, pool)
      stub = systemctl!(dir, [unit])
      load_hold!()
      paused!(root)

      tick(root, start: :unit, path: stub.bin, slots: pool, cgroups: cgroup!(dir, []))

      assert Enum.any?(calls(stub), &(&1 =~ "list-units"))
      refute "systemctl --user stop #{unit}" in calls(stub)
      assert Ash.get!(Loop, loop.id).outcome == nil
      assert items("run_ended") == []
    end

    @tag scenario: "coding-loop/FR-1993/S3"
    test "the silence bound derives from limit_wait unless set or turned off" do
      for {setting, limit_wait, bound} <- [
            {nil, 1800, 7200},
            {nil, 600, 2400},
            {900, 1800, 900},
            {false, 1800, nil}
          ] do
        assert Config.silent_stop_after(silent_stop_after: setting, limit_wait: limit_wait) ==
                 bound
      end
    end
  end

  describe "the alert" do
    @tag scenario: "coding-loop/FR-2046/S1"
    test "each end opens one orchestrator item naming the run and the reason", %{dir: dir} do
      root = repo!(dir, @one)
      pool = pool(dir)
      %{loop: loop, unit: unit} = holder!(root, pool)
      stub = systemctl!(dir, [])
      paused!(root)

      tick(root, path: stub.bin, slots: pool)
      tick(root, path: stub.bin, slots: pool)

      assert [item] = items("run_ended")
      assert item.addressee == "orchestrator"
      assert item.key == "run_ended:c"
      assert item.reason =~ "run #{String.slice(loop.id, 0, 8)}"
      assert item.reason =~ "#{unit} is not active"
      assert item.reason =~ "work is kept"
    end
  end

  describe "a slot that is no git worktree" do
    # A loop of `c` that ended parked on an ask while it held a slot of `pool`.
    defp parked_holder!(root, pool) do
      loop =
        Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
          action: :start
        )

      {:ok, slot} = Slot.take(pool, loop.id)
      File.rm!(slot <> ".hold")
      loop = Ash.update!(loop, %{worktree: slot}, action: :place)

      run =
        Ash.create!(
          TaskRun,
          %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/x"},
          action: :start
        )

      Ash.update!(run, %{ask: "which sku?"}, action: :park)
      Ash.update!(loop, %{outcome: :waiting}, action: :finish)
      slot
    end

    @tag scenario: "coding-loop/FR-2047/S1"
    test "is set aside with its files and freed, and the other slots return", %{dir: dir} do
      root = repo!(dir, @one)
      pool = %{pool(dir) | size: 2}
      broken = parked_holder!(root, pool)
      write!(broken, "lib/a.ex", "half done")
      write!(broken, "_build/dev/lib/a/ebin/a.beam", "beam")

      ended =
        Ash.create!(Loop, %{repo_root: root, changes: ["d"], base: "main", kind: "code"},
          action: :start
        )

      {:ok, good} = Slot.take(pool, ended.id)
      File.rm!(good <> ".hold")
      git!(root, ["worktree", "add", "-q", "--detach", good, "main"])
      LoopMove.finish(Ash.update!(ended, %{worktree: good}, action: :place), :failed)
      paused!(root)

      tick(root, slots: pool)

      assert Slot.owner(broken) == nil
      refute File.exists?(broken)
      assert [aside] = Path.wildcard(broken <> ".broken-*")
      assert File.read!(Path.join(aside, "lib/a.ex")) == "half done"
      assert Slot.owner(good) == nil
      assert %{free: 2} = Watch.slots(pool)

      assert [item] = items("slot_broken")
      assert item.addressee == "orchestrator"
      assert item.reason =~ "slot #{broken} is not a git worktree"
      assert item.reason =~ aside
    end

    @tag scenario: "coding-loop/FR-2047/S1"
    test "an owner file whose directory is gone frees its slot and the other slots return",
         %{dir: dir} do
      root = repo!(dir, @one)
      pool = %{pool(dir) | size: 2}
      gone = parked_holder!(root, pool)
      refute File.exists?(gone)

      ended =
        Ash.create!(Loop, %{repo_root: root, changes: ["d"], base: "main", kind: "code"},
          action: :start
        )

      {:ok, good} = Slot.take(pool, ended.id)
      File.rm!(good <> ".hold")
      git!(root, ["worktree", "add", "-q", "--detach", good, "main"])
      LoopMove.finish(Ash.update!(ended, %{worktree: good}, action: :place), :failed)
      paused!(root)

      tick(root, slots: pool)

      assert Slot.owner(gone) == nil
      assert Slot.owner(good) == nil
      assert %{free: 2} = Watch.slots(pool)
      assert items("slot_broken") == []
      assert Path.wildcard(gone <> ".broken-*") == []
      refute Enum.any?(Ash.read!(Event), &(&1.kind == "slot_broken"))
    end

    @tag scenario: "coding-loop/FR-2047/S1"
    test "a directory that cannot be moved aside keeps its files and its slot held", %{dir: dir} do
      root = repo!(dir, @one)
      pool = pool(dir)
      broken = parked_holder!(root, pool)
      write!(broken, "lib/a.ex", "half done")
      now = System.os_time(:second)
      # Each place the move could go is a full directory, so the rename fails.
      for s <- (now - 1)..(now + 60), do: write!(broken <> ".broken-#{s}", "taken", "x")

      owner = Slot.owner(broken)
      Gc.apply(root, [{:slot, broken, "main", owner}])
      Gc.apply(root, [{:slot, broken, "main", owner}])

      assert File.read!(Path.join(broken, "lib/a.ex")) == "half done"
      assert Slot.owner(broken) != nil
      assert [item] = items("slot_broken")
      assert item.reason =~ "could not be moved aside"
      assert item.reason =~ "stays held"
      assert [_] = for(e <- Ash.read!(Event), e.kind == "slot_broken", do: e)
    end
  end
end
