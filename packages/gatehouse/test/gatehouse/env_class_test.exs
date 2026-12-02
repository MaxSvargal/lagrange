defmodule Gatehouse.EnvClassTest do
  @moduledoc "`testing/FR-1614` S1, S2: slices admitted by free memory, and a port the gate holds for docker."
  # protects: a gate on a busy host neither runs more slices than memory holds nor hands docker a taken port
  use ExUnit.Case, async: true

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
end
