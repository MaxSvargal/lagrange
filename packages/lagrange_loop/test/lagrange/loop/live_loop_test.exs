defmodule Lagrange.Loop.LiveLoopTest do
  # protects: coding-loop/FR-293 a change has at most one live loop, held by
  # a key a parked loop keeps and a settled loop gives back;
  # coding-loop/FR-294 a loop moves only through the allowed
  # states, a refused move is an error the caller handles, and a row with
  # no outcome reads as running.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Log
  alias Lagrange.Loop.Store.{Lease, Loop, LoopMove, TaskRun}
  alias Lagrange.Loop.Watch

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  # The outcome column as the database holds it, not as the action returned it.
  defp stored_outcome(loop) do
    %{rows: [[outcome]]} =
      Lagrange.Loop.Repo.query!("SELECT outcome FROM loops WHERE id = $1", [
        Ecto.UUID.dump!(loop.id)
      ])

    outcome
  end

  @tag scenario: "coding-loop/FR-294/S1"
  test "a finished loop is not finished again", %{dir: dir} do
    root = repo!(dir, @one)
    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    loop = opts[:loop]

    # The unit's process is gone: the watch's orphan check finishes A `failed`.
    Ash.update!(loop, %{owner: dead_pid()}, action: :place)
    tick(root)
    assert stored_outcome(loop) == "failed"
    assert [_] = events(loop, "orphaned")

    # The crash handler of the same loop finishes it `failed` again.
    Watch.run_started(root, loop.id, runner: fn _, _, _, _ -> raise "boom" end)
    assert [_] = events(loop, "crashed")

    assert stored_outcome(loop) == "failed"
    assert [refused] = events(loop, "transition_refused")
    assert refused.data["loop"] == loop.id
    assert refused.data["from"] == "failed"
    assert refused.data["to"] == "failed"
    assert refused.data["action"] == "finish"

    assert {:error, %Ash.Error.Invalid{} = error} =
             Ash.update(Ash.get!(Loop, loop.id), %{outcome: :failed}, action: :finish)

    assert Exception.message(error) =~ "from failed to failed"
    assert stored_outcome(loop) == "failed"
    assert length(events(loop, "transition_refused")) == 2
  end

  @tag scenario: "coding-loop/FR-294/S2"
  test "an old row reads as running", %{dir: dir} do
    root = repo!(dir, @one)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: dead_pid()},
        action: :start
      )

    assert stored_outcome(loop) == nil

    live = Loop |> Ash.Query.for_read(:live, %{repo_root: root}) |> Ash.read!()
    assert Enum.map(live, & &1.id) == [loop.id]

    {:ok, log} = Log.text(root, String.slice(loop.id, 0, 8))
    assert log =~ ~r/^loop \S+ c: running$/m
    assert stored_outcome(loop) == nil
  end

  defp start!(root, changes) do
    {:ok, loop} =
      LoopMove.start(%{
        repo_root: root,
        changes: changes,
        base: "main",
        kind: "code",
        owner: dead_pid()
      })

    loop
  end

  defp run!(loop, change, task) do
    Ash.create!(
      TaskRun,
      %{loop_id: loop.id, repo_root: loop.repo_root, change: change, task: task, branch: "b"},
      action: :start
    )
  end

  # The oracle of `coding-loop/FR-293`: the loops the store holds live on `change`.
  defp live_on(change) do
    %{rows: [[n]]} =
      Lagrange.Loop.Repo.query!(
        "SELECT count(*) FROM loops WHERE (outcome IS NULL OR outcome = 'waiting') AND $1 = ANY(changes)",
        [change]
      )

    n
  end

  defp leases(root, change) do
    Lease |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.change == change))
  end

  @tag scenario: "coding-loop/FR-293/S1"
  test "a second start of a live change is refused", %{dir: dir} do
    root =
      repo!(
        dir,
        Map.put(@one, "d", planned("status: approved\n", %{tasks: tasks(["1.1 Other"])}))
      )

    a = start!(root, ["c"])

    {{:refused, reasons}, script} = run_loop(root, ["c", "d"], [])
    text = Enum.join(reasons, "\n")
    assert ScriptedAgent.requests(script) == []
    assert text =~ "c"
    assert text =~ a.id
    assert live_on("c") == 1
    assert live_on("d") == 0
    assert leases(root, "d") == []
    assert [%{loop_id: id}] = leases(root, "c")
    assert id == a.id
  end

  @tag scenario: "coding-loop/FR-293/S2"
  test "two starts at once take one key", %{dir: dir} do
    root = repo!(dir, @one)
    params = %{repo_root: root, changes: ["c"], base: "main", kind: "code"}

    results =
      [1, 2]
      |> Enum.map(fn _ -> Task.async(fn -> LoopMove.start(params) end) end)
      |> Task.await_many(30_000)

    assert [{:ok, _}] = Enum.filter(results, &match?({:ok, _}, &1))
    assert [{:refused, _}] = Enum.filter(results, &match?({:refused, _}, &1))
    assert live_on("c") == 1
  end

  @tag scenario: "coding-loop/FR-293/S5"
  test "a parked loop keeps its change", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, ["c"])
    run = run!(a, "c", "1.1")
    Ash.update!(run, %{ask: "which lot?"}, action: :park)
    {:ok, a} = LoopMove.park(a)

    tick(root)
    refute_received {:started, _, ["c"], _}

    {{:refused, reasons}, _} = run_loop(root, ["c"], [])
    text = Enum.join(reasons, "\n")
    assert text =~ String.slice(a.id, 0, 8)
    assert text =~ "which lot?"

    assert live_on("c") == 1
    assert Ash.get!(Loop, a.id).outcome == :waiting
    assert [%{loop_id: id}] = leases(root, "c")
    assert id == a.id
  end

  @tag scenario: "coding-loop/FR-293/S6"
  test "a waiting loop with no open run is settled", %{dir: dir} do
    root = repo!(dir, @one)
    a = start!(root, ["c"])
    old = run!(a, "c", "1.1")
    Ash.update!(old, %{ask: "gone"}, action: :fault)
    new = run!(a, "c", "1.1")
    Ash.update!(new, %{}, action: :converge)
    {:ok, _} = LoopMove.park(a)

    tick(root)

    assert Ash.get!(Loop, a.id).outcome == :converged
    assert leases(root, "c") == []
    assert live_on("c") == 0
    assert {:ok, b} = LoopMove.start(%{repo_root: root, changes: ["c"], base: "main"})
    assert [%{loop_id: id}] = leases(root, "c")
    assert id == b.id
  end

  @tag scenario: "coding-loop/FR-293/S3"
  test "a duplicate watch tick starts nothing twice", %{dir: dir} do
    root = repo!(dir, @one)
    test = self()
    start = fn kind, changes, o -> send(test, {:started, kind, changes, o}) end

    results =
      [1, 2]
      |> Enum.map(fn n ->
        worktrees = Path.join(dir, "worktrees-#{n}")
        Task.async(fn -> tick(root, start: start, worktrees: worktrees) end)
      end)
      |> Task.await_many(120_000)

    assert Enum.all?(results, &is_map/1)
    assert live_on("c") == 1
    assert_received {:started, "code", ["c"], opts}
    refute_received {:started, _, ["c"], _}
    assert [refused] = events(opts[:loop], "start_refused")
    assert refused.change == "c"
    assert refused.data["holder"] == opts[:loop].id
  end

  # A `systemd-run` that records each unit it starts as live, and a
  # `systemctl` that answers for the live units.
  @run ~S"""
  d=$(dirname "$0")
  while [ $# -gt 0 ]; do
    if [ "$1" = "--unit" ]; then echo "$2" >> "$d/live"; fi
    shift
  done
  """

  @ctl ~S"""
  d=$(dirname "$0")
  case "$*" in
    *Version*) echo 255 ;;
    *" stop "*)
      for u in "$@"; do :; done
      echo "$u" >> "$d/stopped"
      grep -vx "$u" "$d/live" > "$d/live.n" 2>/dev/null; mv "$d/live.n" "$d/live" ;;
    *ActiveState*)
      for u in "$@"; do :; done
      if grep -qx "$u" "$d/live" 2>/dev/null; then echo active; else echo inactive; fi ;;
  esac
  """

  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [{"systemd-run", @run}, {"systemctl", @ctl}] do
      File.write!(Path.join(bin, name), "#!/bin/sh\n" <> body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    bin
  end

  defp units(bin) do
    case File.read(Path.join(bin, "live")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @tag scenario: "coding-loop/FR-293/S7"
  test "deliveries of one loop run one at a time", %{dir: dir} do
    root = repo!(dir, @one)
    bin = fakes(dir)
    Lagrange.Loop.Limits.set_turns(2)
    a = start!(root, ["c"])

    [r1, r2] =
      for task <- ["1.1", "1.2"] do
        run = Ash.update!(run!(a, "c", task), %{ask: "which lot of #{task}?"}, action: :park)

        assert {:ok, :decided, _} =
                 Lagrange.Loop.Decide.decide(root, {:run, run.id}, "lot 2",
                   person: "ann",
                   surface: "cli"
                 )

        run
      end

    {:ok, _} = LoopMove.park(a)
    path = bin <> ":" <> System.get_env("PATH", "")

    tick(root, start: :unit, path: path)
    assert units(bin) == ["lagrange-answer-" <> String.slice(r1.id, 0, 8)]

    File.write!(Path.join(bin, "live"), "")

    Lagrange.Loop.Store.Item
    |> Ash.read!()
    |> Enum.filter(&(&1.target == "ask:" <> r1.id))
    |> Enum.each(&Ash.update!(&1, %{}, action: :close))

    tick(root, start: :unit, path: path)
    assert units(bin) == ["lagrange-answer-" <> String.slice(r2.id, 0, 8)]
    assert events(a, "fenced") == []
  end

  # A loop recorded before the key table existed: started, then its keys removed.
  defp keyless!(root, changes, owner) do
    loop = start!(root, changes)
    Lease |> Ash.read!() |> Enum.filter(&(&1.loop_id == loop.id)) |> Enum.each(&Ash.destroy!/1)
    Ash.update!(loop, %{owner: owner}, action: :place)
  end

  @tag scenario: "coding-loop/FR-293/S4"
  test "an old duplicate is stopped and keeps its work", %{dir: dir} do
    root = repo!(dir, @one)
    bin = fakes(dir)
    unit = "lagrange-loop-0a0a0a0a"
    File.write!(Path.join(bin, "live"), unit <> "\n")

    a = keyless!(root, ["c"], unit)
    worktree = Path.join(dir, "wt-a")
    git!(root, ["worktree", "add", "-q", "-b", "loop/a", worktree, "main"])
    a = Ash.update!(a, %{worktree: worktree}, action: :place)
    run = run!(a, "c", "1.1")
    File.write!(Path.join(worktree, "half.txt"), "half done\n")

    b = keyless!(root, ["c"], System.pid())
    assert live_on("c") == 2

    tick(root, path: bin <> ":" <> System.get_env("PATH", ""))

    assert [%{loop_id: holder}] = leases(root, "c")
    assert holder == b.id
    assert stored_outcome(b) == nil
    assert File.read!(Path.join(bin, "stopped")) =~ unit

    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"
    assert git!(root, ["show", ref <> ":half.txt"]) == "half done"
    assert stored_outcome(a) == "failed"
    assert live_on("c") == 1

    assert [item] =
             Lagrange.Loop.Store.Item
             |> Ash.read!()
             |> Enum.filter(&(&1.repo_root == root and &1.kind == "duplicate"))

    assert item.change == "c"
    assert item.reason =~ a.id
    assert item.reason =~ b.id
  end

  @tag scenario: "coding-loop/FR-293/S4"
  test "a loop the adoption covers in part is stopped as a duplicate", %{dir: dir} do
    root = repo!(dir, @one)
    bin = fakes(dir)
    unit = "lagrange-loop-0b0b0b0b"
    File.write!(Path.join(bin, "live"), unit <> "\n")

    a = keyless!(root, ["c", "d"], unit)
    b = keyless!(root, ["c"], System.pid())
    assert live_on("c") == 2

    tick(root, path: bin <> ":" <> System.get_env("PATH", ""))

    assert [%{loop_id: holder}] = leases(root, "c")
    assert holder == b.id
    assert leases(root, "d") == []
    assert stored_outcome(a) == "failed"
    assert stored_outcome(b) == nil
    assert [%{data: %{"reason" => "it ran beside" <> _}}] = events(a, "duplicate")
    assert File.read!(Path.join(bin, "stopped")) =~ unit
    assert live_on("c") == 1
    assert live_on("d") == 0

    assert [item] =
             Lagrange.Loop.Store.Item
             |> Ash.read!()
             |> Enum.filter(&(&1.repo_root == root and &1.kind == "duplicate"))

    assert item.change == "c"
    assert item.reason =~ a.id
    assert item.reason =~ b.id
  end
end
