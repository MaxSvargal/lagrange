# protects: coding-loop/FR-10324 no pass of the watch tick holds the start step: a hung pass runs
# beside it, is ended at its deadline as a critical item and runs again; a start reads claims,
# holds and moved changes fresh; an idle tick's git calls do not grow with the branches.
defmodule Lagrange.Loop.WatchBesideTest do
  # Sync: node_global -- it counts every git process the node starts.
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Gatehouse.OpenSpec.Carried
  alias Lagrange.Loop.PushedClaims
  alias Lagrange.Loop.Stand.World
  alias Lagrange.Loop.Store.Item
  alias Lagrange.Loop.Watch.Beside

  @moduletag timeout: 300_000

  @passes ~w(train after_landing handbacks effect_check hold_lift warm settle base_changed
             pushed_claims lifts health_red staging)
  @ten_minutes 600_000

  defp lanes!(opts \\ []) do
    {:ok, pid} = Beside.start_link(opts)
    on_exit(fn -> if Process.alive?(pid), do: Process.exit(pid, :kill) end)
    pid
  end

  defp hang(steps), do: {steps, fn -> Process.sleep(@ten_minutes) end}

  defp quiet(beside),
    do: for(%{lane: lane} <- Beside.report(beside), do: Beside.await(beside, lane, 60_000))

  defp open(root, key) do
    Item
    |> Ash.Query.filter(repo_root == ^root and key == ^key and is_nil(closed_at))
    |> Ash.Query.load(:severity)
    |> Ash.read!()
  end

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    # Hand-backs are read from `origin`, pushed claims from `server`.
    for name <- ~w(origin server), do: git!(root, ["remote", "add", name, remote])
    git!(root, ["push", "-q", "origin", "main"])
  end

  defp lane!(root, name, change) do
    git!(root, ["checkout", "-q", "-b", name, "main"])
    path = Path.join(root, "openspec/changes/#{change}/tasks.md")
    File.write!(path, File.read!(path) <> "\n- [x] 9.9 #{name}\n")
    git!(root, ["commit", "-qam", "#{name}\n\nChange: #{change}"])
    git!(root, ["push", "-q", "origin", name])
    git!(root, ["checkout", "-q", "main"])
    git!(root, ["fetch", "-q", "origin"])
  end

  test "a startable change starts within the limit while every heavy pass takes ten minutes",
       %{dir: dir} do
    beside = lanes!()
    tick = [beside: beside, base_wait: 60_000, fault: hang(@passes)]
    w = stand_world(dir, %{"c" => planned("status: approved\n", %{spec: nil})}, tick: tick)

    {us, w} = :timer.tc(fn -> World.step(w) end)

    assert us < 120_000_000
    assert [%{change: "c"} | _] = World.task_runs(w.root)
    assert Beside.await(beside, "handbacks", 0) == :running
  end

  test "a hung read of the base leaves the starts on the last view, a moved change waits",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    beside = lanes!()
    opts = [beside: beside, base_wait: 60_000]

    assert %{start: []} = tick(root, opts ++ [fault: "start"])
    quiet(beside)

    path = Path.join(root, "openspec/changes/d/tasks.md")
    File.write!(path, File.read!(path) <> "\n- [ ] 9.9 more\n")
    git!(root, ["commit", "-qam", "move d"])

    decision = tick(root, beside: beside, base_wait: 50, fault: hang(["base"]))

    assert decision.start == [["c"]]
    assert {"d", why} = List.keyfind(decision.waiting, "d", 0)
    assert why =~ "moved on the base"
    assert_received {:started, _, ["c"], _}
    refute_received {:started, _, ["d"], _}
  end

  test "before the first read of the base nothing starts and the tick is not stamped",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    decision = tick(root, beside: lanes!(), base_wait: 50, fault: hang(["base"]))
    assert decision.start == []
    refute decision.complete
  end

  test "a pass past its deadline is one critical item, the starts go on, and it runs again",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    beside = lanes!(deadline: 5_000)
    opts = [beside: beside, base_wait: 60_000]

    assert %{start: [["c"]]} = tick(root, opts ++ [fault: hang(["handbacks"])])
    assert Beside.await(beside, "handbacks", 30_000) == :idle

    late = tick(root, opts ++ [fault: hang(["handbacks"])])
    refute late.complete
    assert "tick-step:beside:handbacks" in late.failed
    assert [%{severity: "critical"}] = open(root, "tick-step:beside:handbacks")

    Beside.await(beside, "handbacks", 30_000)
    tick(root, opts)
    quiet(beside)
    assert tick(root, opts).complete
    assert open(root, "tick-step:beside:handbacks") == []
  end

  test "a pass that raises beside the tick is one critical item; the start step runs",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    beside = lanes!()
    opts = [beside: beside, base_wait: 60_000, fault: "settle"]

    assert %{start: [["c"]]} = tick(root, opts)
    quiet(beside)
    assert "tick-step:settle" in tick(root, opts).failed
    assert [%{severity: "critical"}] = open(root, "tick-step:settle")
  end

  test "a branch with no known answer holds its change until the claims pass read it",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    shared!(dir, root)
    lane!(root, "lane/c", "c")
    git!(root, ["merge", "-q", "--squash", "lane/c"])
    git!(root, ["commit", "-qm", "land c"])
    git!(root, ["push", "-q", "origin", "main"])

    assert %{"c" => _} = PushedClaims.read(root, ask: false)
    assert PushedClaims.read(root) == %{}
    assert PushedClaims.read(root, ask: false) == %{}
  end

  test "an answer on a hand-back outlives the BEAM that asked", %{dir: dir} do
    root = Path.expand(repo!(dir, %{"c" => planned()}))
    shared!(dir, root)
    lane!(root, "lane/c", "c")
    assert [%{branch: "lane/c"}] = Carried.handbacks(root)

    forget = fn ->
      :ets.match_delete(Carried.Landed, {{root, :_, :_}, :_})
      :ets.match_delete(Carried.Landed, {{root, :_}, :_})
    end

    forget.()
    cold = spawned(fn -> Carried.handbacks(root) end)
    forget.()
    File.rm!(Path.join(root, ".git/gatehouse/landed.etf"))
    unkept = spawned(fn -> Carried.handbacks(root) end)
    assert cold < unkept

    forget.()
    File.write!(Path.join(root, ".git/gatehouse/landed.etf"), "torn")
    assert [%{branch: "lane/c"}] = Carried.handbacks(root)
  end

  test "an idle tick and one after main moved spawn no git per branch", %{dir: dir} do
    [few, many] =
      for n <- [2, 9] do
        sub = Path.join(dir, "n#{n}")
        File.mkdir_p!(sub)
        root = repo!(sub, %{"c" => planned(), "d" => planned()})
        shared!(sub, root)
        for i <- 1..n, do: lane!(root, "lane/c#{i}", "c")
        for _ <- 1..3, do: tick(root)
        idle = spawned(fn -> tick(root) end)

        File.write!(Path.join(root, "other.txt"), "x")
        git!(root, ["add", "-A"])
        git!(root, ["commit", "-qm", "move main"])
        git!(root, ["push", "-q", "origin", "main"])
        {idle, spawned(fn -> tick(root) end)}
      end

    assert few == many
    IO.puts("git spawns of an idle tick, of a tick after main moved: #{inspect(many)}")
  end

  # The git processes `fun` starts, each one a trace file: git traces only while the
  # directory `test_helper.exs` names exists.
  defp spawned(fun) do
    trace = System.fetch_env!("GIT_TRACE2_EVENT")
    File.mkdir_p!(trace)

    try do
      fun.()
      length(File.ls!(trace))
    after
      File.rm_rf!(Path.dirname(trace))
    end
  end
end
