defmodule Gatehouse.EnvClassTest do
  @moduledoc "`testing/FR-1614` S1, S2 and `testing/FR-1615` S1, S2: admission, the held port, and the class-gated rerun."
  # protects: a gate on a busy host neither runs more slices than memory holds nor hands docker a taken port
  use ExUnit.Case, async: true

  alias Gatehouse.EnvClass
  alias Gatehouse.HeldPort
  alias Gatehouse.Tests.Lanes

  @gb 1024 * 1024 * 1024
  @peak 4 * @gb
  @reserve 8 * @gb

  defp drive(_running, 8, peak), do: peak

  defp drive(running, done, peak) do
    receive do
      {:in, pid} -> drive([pid | running], done, max(peak, length(running) + 1))
    after
      300 ->
        case running do
          [pid | rest] ->
            send(pid, :go)
            assert_receive {:out, ^pid}, 2_000
            drive(rest, done + 1, peak)

          [] ->
            flunk("no slice runs and #{8 - done} wait")
        end
    end
  end

  @tag scenario: "testing/FR-1614/S1"
  test "memory bounds the slices" do
    pool =
      Lanes.slot_pool(
        cap: 20,
        idle: fn -> 20 end,
        headroom: 0,
        db_cases: 20,
        free: fn -> @reserve + 3 * @peak end,
        reserve: @reserve,
        clock: fn -> 0 end,
        recheck: 20,
        turns: fn -> 0 end
      )

    test = self()

    for _ <- 1..8 do
      spawn_link(fn ->
        send(pool, {:take, self(), @peak})

        receive do
          :slot -> send(test, {:in, self()})
        end

        receive do
          :go ->
            send(pool, {:give, self()})
            send(test, {:out, self()})
        end
      end)
    end

    assert drive([], 0, 0) == 3
  end

  @tag scenario: "testing/FR-1614/S2"
  test "a taken port is not given to docker" do
    {:ok, taken} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, busy} = :inet.port(taken)
    on_exit(fn -> :gen_tcp.close(taken) end)

    ports = :counters.new(1, [])

    take = fn ->
      case :counters.get(ports, 1) do
        0 ->
          :counters.add(ports, 1, 1)
          {busy, fn -> :ok end}

        _ ->
          HeldPort.take()
      end
    end

    docker = fn port ->
      case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, reuseaddr: true) do
        {:ok, socket} ->
          :gen_tcp.close(socket)
          {"c0ffee\n", 0}

        {:error, :eaddrinuse} ->
          {"docker: Error response from daemon: bind 127.0.0.1:#{port}: address already in use.\n",
           125}
      end
    end

    test = self()
    record = fn row -> send(test, {:row, row}) end

    assert {"c0ffee\n", 0} = HeldPort.run(docker, take: take, record: record)
    assert_received {:row, %{"class" => "port_bind", "port" => ^busy, "attempt" => 1} = row}
    assert row["line"] =~ "address already in use"
    refute_received {:row, _}
  end

  test "a start refused on every port stops after three tries" do
    {port, release} = HeldPort.take()
    assert is_integer(port) and port > 0
    release.()

    refused = fn _port -> {"address already in use\n", 125} end
    test = self()

    assert {_, 125} =
             HeldPort.run(refused,
               take: fn -> {1, fn -> :ok end} end,
               record: &send(test, {:row, &1["attempt"]})
             )

    assert_received {:row, 1}
    assert_received {:row, 2}
    refute_received {:row, 3}
  end

  defp retry(status, log, reruns) do
    test = self()
    left = :counters.new(1, [])

    rerun = fn ->
      :counters.add(left, 1, 1)
      send(test, :rerun)
      Enum.at(reruns, :counters.get(left, 1) - 1)
    end

    EnvClass.retry(status, log, rerun,
      step: "test",
      slice: "gatehouse",
      record: &send(test, {:row, &1})
    )
  end

  @tag scenario: "testing/FR-1615/S1"
  test "a classed failure is retried once and recorded" do
    assert retry(137, "Killed\n", [{0, "42 tests, 0 failures\n"}]) == 0

    assert_received :rerun
    refute_received :rerun

    assert_received {:row,
                     %{
                       "class" => "oom_137",
                       "step" => "test",
                       "slice" => "gatehouse",
                       "attempt" => 1,
                       "line" => "Killed"
                     }}

    refute_received {:row, _}
  end

  @tag scenario: "testing/FR-1615/S2"
  test "an unclassed failure is final" do
    log = """
      1) test totals (Gatehouse.SomeTest)
         Assertion with == failed
         left: 1
         right: 2

    42 tests, 1 failure
    """

    assert retry(2, log, [{0, ""}]) == 2
    refute_received :rerun
    refute_received {:row, _}
  end

  test "the same class twice is the environment's red, not the tree's" do
    deadlock = "** (Postgrex.Error) ERROR 40P01 (deadlock_detected) deadlock detected\n"

    assert retry(2, deadlock, [{2, deadlock}]) == {:env, "pg_deadlock_40P01", 2}
    assert_received {:row, %{"class" => "pg_deadlock_40P01", "attempt" => 1}}
    refute_received {:row, _}
  end

  @port_taken """
    1) test reaches the daemon (Lagrange.DockerTest)
       ** (RuntimeError) docker run failed: Error response from daemon: listen tcp4 127.0.0.1:35052: bind: address already in use
  """

  test "a test that fails alone only for a class is retried once with its lane" do
    alone = @port_taken <> "\n1 test, 1 failure\n" <> @port_taken

    assert retry({:fails_alone, 2, ["test reaches the daemon"]}, alone, [{0, ""}]) == 0
    assert_received :rerun
    assert_received {:row, %{"class" => "port_bind"}}

    assert retry({:fails_alone, 2, ["test reaches the daemon"]}, alone, [{2, alone}]) ==
             {:env, "port_bind", 2}
  end

  test "a test that fails alone for a real assertion keeps its verdict" do
    alone = """
    #{@port_taken}
      2) test totals (Gatehouse.SomeTest)
         Assertion with == failed
         left: 1
         right: 2

    2 tests, 2 failures
    """

    status = {:fails_alone, 2, ["test reaches the daemon", "test totals"]}
    assert retry(status, alone, [{0, ""}]) == status
    refute_received :rerun
    refute_received {:row, _}

    unclassed = {:fails_alone, 2, ["test reaches the daemon"]}
    assert retry(unclassed, @port_taken, [{1, "1 test, 1 failure\n"}]) == unclassed
    assert_received :rerun
  end

  test "a timeout is a class only while the host is loaded" do
    log = "** (ExUnit.TimeoutError) test timed out after 60000ms\n"

    assert EnvClass.classify(log, loaded: fn -> false end) == nil
    assert {"load_timeout", _line} = EnvClass.classify(log, loaded: fn -> true end)
  end
end
