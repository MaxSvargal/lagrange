defmodule Lagrange.Loop.BoundedWaitTest do
  # protects: coding-loop/FR-012 a loop's wait for a turn slot or a heavy-run seat ends at 60
  # minutes with one event and exit 75; coding-loop/FR-010 no on_wait records nothing
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Gate, HostProfile, Inbox, TurnSlots}
  alias Lagrange.Loop.Store.Event

  @hour 60 * 60 * 1000

  # A clock that moves only when a waiter sleeps, a minute per sleep, and
  # calls `at` with the minutes it reads after each move.
  defp clock(at \\ fn _minutes -> :ok end) do
    {:ok, clock} = Agent.start_link(fn -> 0 end)
    now = fn -> Agent.get(clock, & &1) end

    sleep = fn _ms ->
      Agent.update(clock, &(&1 + 60_000))
      at.(div(now.(), 60_000))
    end

    [clock: now, sleep: sleep]
  end

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root"), lanes: 1))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp repo_events(root, kind) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: Path.expand(root)})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == kind))
  end

  defp branch(root) do
    [started] = repo_events(root, "loop_started")
    started.data["branches"]["c"]
  end

  defp one_task(dir), do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

  describe "coding-loop/FR-012/S4" do
    @describetag scenario: "coding-loop/FR-012/S4"

    test "a turn slot held past the bound records one event, keeps the branch and exits 75", %{
      dir: dir
    } do
      root = one_task(dir)
      profile = profile!(dir)
      held = TurnSlots.take(HostProfile.turns_dir(profile), 1)
      assert held

      assert catch_exit(
               run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
                 profile: profile,
                 waits: clock()
               )
             ) == {:shutdown, 75}

      assert [ran_out] = repo_events(root, "wait_ran_out")
      assert ran_out.data["on"] == "turn_slot"
      assert ran_out.data["waited_ms"] == @hour
      assert {:ok, _} = Lagrange.Loop.Git.run(root, ["rev-parse", "--verify", branch(root)])
      assert File.exists?(held)
    end

    test "a turn slot freed before the bound lets the turn run", %{dir: dir} do
      root = one_task(dir)
      profile = profile!(dir)
      held = TurnSlots.take(HostProfile.turns_dir(profile), 1)
      free = fn minutes -> if minutes == 30, do: File.rm!(held) end

      {{:ok, :converged, _loop}, _} =
        run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
          profile: profile,
          waits: clock(free)
        )

      assert repo_events(root, "wait_ran_out") == []
    end

    test "a gate check whose heavy-run wait ran out records one event, keeps the task and parks",
         %{dir: dir} do
      root = one_task(dir)
      bound = Path.join(dir, "bound")

      gate = Path.join(dir, "gate.sh")

      line =
        JSON.encode!(%{
          name: "heavy_run",
          status: "environment",
          kind: "heavy_run",
          findings: [%{message: "mix prepush waited 60 min for another run"}]
        })

      File.write!(gate, "echo \"$GATEHOUSE_HEAVY_WAIT_MS\" > #{bound}\necho '#{line}'\nexit 75\n")

      check = fn wt, gate_name, base, opts ->
        if gate_name == "prepush",
          do: Gate.check(wt, gate_name, base, Keyword.put(opts, :command, ["sh", gate])),
          else: check(wt)
      end

      assert {{:ok, :waiting, _loop}, _} =
               run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check)

      assert File.read!(bound) == "#{@hour}\n"
      assert [ran_out] = repo_events(root, "wait_ran_out")
      assert ran_out.data["on"] == "heavy_run"
      assert ran_out.data["gate"] == "prepush"
      assert [parked] = repo_events(root, "finish_parked")
      assert parked.data["reason"] =~ "heavy seat"
      assert [_one] = subjects(root, branch(root))
    end

    test "a heavy-run seat held past the bound records one wait and exits 75", %{dir: dir} do
      {:ok, holder} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
      {:ok, port} = :inet.port(holder)
      root = gatehouse_root!(dir)
      test = self()

      exit =
        heavy(port, fn ->
          catch_exit(
            Gatehouse.HeavyRun.hold(
              "mix prepush",
              fn -> send(test, :ran) end,
              [root: root] ++ clock()
            )
          )
        end)

      assert exit == {:shutdown, 75}
      refute_received :ran
      assert [wait] = Gatehouse.Events.read(root, kind: "wait", with_test: true)
      assert wait["data"]["on"] == "heavy_run"
      assert wait["data"]["ran_out"] == true
      assert wait["data"]["ms"] == @hour
      :gen_tcp.close(holder)
    end

    test "a heavy-run seat freed before the bound runs the work" do
      {:ok, holder} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
      {:ok, port} = :inet.port(holder)
      free = fn minutes -> if minutes == 30, do: :gen_tcp.close(holder) end

      assert heavy(port, fn ->
               Gatehouse.HeavyRun.hold("mix prepush", fn -> :ran end, clock(free))
             end) == :ran
    end
  end

  @tag scenario: "coding-loop/FR-010/S3"
  test "with no on_wait two person items record nothing and the next task runs", %{dir: dir} do
    root = one_task(dir)

    for change <- ["a", "b"] do
      item = %{"kind" => "approval", "change" => change, "addressee" => "person"}
      assert Inbox.notify(root, [], item) == {:error, :missing}
    end

    assert Ash.read!(Event) |> Enum.filter(&(&1.kind =~ "on_wait")) == []
    {{:ok, :converged, _loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
  end

  defp gatehouse_root!(dir) do
    root = Path.join(dir, "gate_root")
    File.mkdir_p!(root)
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: root)
    File.write!(Path.join(root, ".git/info/exclude"), "*\n")
    root
  end

  defp heavy(port, fun) do
    Gatehouse.Config.put_override(:heavy_port, port)
    Gatehouse.Config.put_override(:heavy_runs, 1)
    Gatehouse.Config.put_override(:heavy_wait_ms, @hour)
    Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})

    try do
      fun.()
    after
      Gatehouse.Config.delete_override(:heavy_port)
      Gatehouse.Config.delete_override(:heavy_runs)
      Gatehouse.Config.delete_override(:heavy_wait_ms)
      Gatehouse.Config.delete_override(:docker_free_bytes)
    end
  end
end
