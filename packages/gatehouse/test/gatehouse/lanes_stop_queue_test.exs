defmodule Gatehouse.Tests.LanesStopQueueTest do
  @moduledoc "`testing/FR-1328`: a lane that will not start does not wait for a slot."
  # protects: a stopped run reports its queued lanes at once and takes no slot for them
  # Sync: node_global -- S3 and S4 time withdrawals (1 s each, 300 ms for none), which the compile load of async neighbours outlasts.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 120_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The test process is the slot pool, passed as `slots:`, never the node's: it
  # admits only the lanes it names, so a lane that waits for admission waits
  # for the test, as under a 30 s settle. Each lane's machine slot comes from
  # a heavy port block of the test's own, so no other run holds them all.
  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    %{root: root}
  end

  defp script(root, name, body) do
    File.write!(Path.join(root, name), "#!/bin/sh\n" <> body)
    File.chmod!(Path.join(root, name), 0o755)
    {name, "", {:script, "./" <> name}, [{"MIX_ENV", "test"}]}
  end

  defp lanes(root, queued) do
    [script(root, "first.sh", "exit 1\n")] ++
      for n <- 1..queued, do: script(root, "queued#{n}.sh", "exit 0\n")
  end

  # Runs in a task; returns the run's outcome and the held-back count it recorded.
  defp start(lanes, root, opts \\ []) do
    opts = Keyword.merge([slots: self(), keep_going: false], opts)

    Task.async(fn ->
      result =
        try do
          Lanes.run(
            lanes,
            nil,
            [root: root, compile: false, alone_reruns: 0, metered: false] ++ opts
          )
        rescue
          error in Mix.Error -> {:raised, Exception.message(error)}
        end

      {result, Process.get(:gatehouse_red_stop)}
    end)
  end

  # Every take of the first `count` lanes, as {pid, message}, in arrival order.
  defp takes(count) do
    for _ <- 1..count do
      assert_receive {:take, pid, _cost, :sized, _scenarios, _settle} = message, 20_000
      {pid, message}
    end
  end

  # The failed lane withdraws its run's lanes before it gives its slot back, so
  # every withdrawal is in the mailbox when the give arrives.
  defp withdrawn_by(lane) do
    assert_receive {:give, ^lane}, 20_000
    answer_withdrawals([])
  end

  defp answer_withdrawals(acc) do
    receive do
      {:withdraw, pid, ref} ->
        send(pid, {ref, :withdrawn})
        answer_withdrawals([pid | acc])
    after
      0 -> acc
    end
  end

  defp withdrawals(count, acc \\ []) do
    if length(acc) >= count do
      acc
    else
      assert_receive {:withdraw, pid, ref}, 1_000
      send(pid, {ref, :withdrawn})
      withdrawals(count, [pid | acc])
    end
  end

  @tag scenario: "testing/FR-1328/S1"
  test "queued lanes report at once after the stop", %{root: root} do
    task = start(lanes(root, 60), root)
    [{first, _} | rest] = takes(61)
    assert length(rest) == 60

    send(first, {:slot, nil})

    # Every queued lane is withdrawn at the stop, and the pool answers each
    # withdrawal as the real pool does; no queued lane is ever given a slot.
    withdrawn = withdrawn_by(first)
    assert Enum.all?(rest, fn {pid, _} -> pid in withdrawn end)

    assert {{:raised, message}, %{"not_started" => 60}} = Task.await(task, 20_000)
    assert message =~ "not started"
    # No lane of the run took a slot after the stop.
    refute_received {:take, _, _, _, _, _}
  end

  @tag scenario: "testing/FR-1328/S2"
  test "a lane behind a predecessor asks for no slot after the stop" do
    stop = :atomics.new(1, [])
    predecessor = spawn(fn -> receive do: (:end -> :ok) end)

    pool = self()
    waiting = Task.async(fn -> Lanes.await_slot(predecessor, pool, {1, nil, nil}, stop) end)
    :atomics.put(stop, 1, 1)
    send(predecessor, :end)

    assert :stopped == Task.await(waiting, 1_000)
    refute_received {:take, _, _, _, _, _}
  end

  test "a waiting lane ends when its pool does", %{root: root} do
    pool = spawn(fn -> receive do: (:end -> exit(:broken)) end)
    stop = :atomics.new(1, [])
    waiting = Task.async(fn -> Lanes.await_slot(nil, pool, {1, nil, nil}, stop) end)
    lanes = [script(root, "one.sh", "exit 0\n"), script(root, "two.sh", "exit 0\n")]
    run = start(lanes, root, slots: pool)

    unit =
      Task.async(fn ->
        assert_raise Mix.Error, ~r/pool ended.*broken/, fn ->
          Lanes.with_slot(nil, fn -> :ran end, "lane", :infinity, pool)
        end
      end)

    refute Task.yield(waiting, 200)
    send(pool, :end)

    assert {:pool_down, :broken} = Task.await(waiting, 1_000)
    assert %Mix.Error{} = Task.await(unit, 1_000)
    assert {{:raised, message}, _} = Task.await(run, 20_000)
    assert message =~ "one"
  end

  @tag scenario: "testing/FR-1328/S3"
  test "a take that arrives after the stop is withdrawn too", %{root: root} do
    stop = :atomics.new(1, [])
    :atomics.put(stop, 1, 1)
    passing = for n <- 1..6, do: script(root, "late#{n}.sh", "exit 0\n")
    task = start(passing, root, stop: stop)
    takes(6)

    # Every lane is withdrawn by the sweep over the run's lanes, none ran.
    assert length(withdrawals(6)) == 6

    # The held-back lanes start again as a new run, with a flag of its own.
    for _ <- 1..6 do
      assert_receive {:take, pid, _, :sized, _, _}, 5_000
      send(pid, {:slot, nil})
    end

    assert {:ok, nil} = Task.await(task, 20_000)
  end

  @tag scenario: "testing/FR-1328/S4"
  test "keep-going leaves every lane waiting for its slot", %{root: root} do
    task = start(lanes(root, 3), root, keep_going: true)
    [{first, _} | rest] = takes(4)

    send(first, {:slot, nil})
    refute_receive {:withdraw, _, _}, 300

    for {pid, _} <- rest do
      send(pid, {:slot, nil})
    end

    assert {{:raised, message}, %{"not_started" => 0}} = Task.await(task, 20_000)
    refute message =~ "not started"
  end

  @tag scenario: "testing/FR-1328/S5"
  test "another run keeps its place", %{root: root} do
    other = Path.join(root, "other")
    File.mkdir_p!(other)

    first = start(lanes(root, 3), root)
    taken = takes(4)
    second = start([script(other, "second.sh", "exit 0\n")], other)
    taken = taken ++ takes(1)

    {first_pid, _} = hd(taken)
    send(first_pid, {:slot, nil})
    # Four lanes of the first run, the lane itself included, are withdrawn; the
    # other run's lane is not.
    withdrawn = withdrawn_by(first_pid)
    queued = for {pid, _} <- taken, pid not in withdrawn, do: pid
    assert [_other_run_lane] = queued

    assert {{:raised, _}, %{"not_started" => 3}} = Task.await(first, 20_000)

    send(hd(queued), {:slot, nil})
    assert {:ok, _} = Task.await(second, 20_000)
  end
end
