defmodule Gatehouse.HeavyRun.IdleGuestTest do
  use ExUnit.Case, async: true

  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.{Config, HeavyRun}
  alias Gatehouse.Tests.Lanes

  # protects: testing/FR-1512, a holder down to two lanes and half its cores idle lets one queued run in, a busy one keeps the seat

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @idle %{running: 1, waiting: 0, idle: 12}

  defp seat_queue(dir) do
    context = queue(dir)

    %{
      context
      | env: List.keystore(context.env, "GATEHOUSE_SEAT_CPUS", 0, {"GATEHOUSE_SEAT_CPUS", "16"})
    }
  end

  defp port(context),
    do: context.queue |> Path.basename() |> String.trim_leading("queue-") |> String.to_integer()

  # A holder in the seat directory: this process on the seat's port, its record and its board.
  defp hold(context, board) do
    {:ok, socket} = :gen_tcp.listen(port(context), ip: {127, 0, 0, 1}, active: false)
    File.mkdir_p!(Path.join(context.dir, "gatehouse"))

    record = %{
      token: "holder-token",
      label: "mix prepush",
      pid: System.pid(),
      dir: context.dir,
      since: DateTime.to_iso8601(DateTime.utc_now())
    }

    File.write!(seat_file(context), JSON.encode!(record))
    board(context, board)
    socket
  end

  defp board(context, board, opts \\ []) do
    row =
      Map.merge(board, %{
        token: opts[:token] || "holder-token",
        at: System.os_time(:second) - Keyword.get(opts, :ago, -3_600)
      })

    File.write!(seat_file(context) <> ".board-#{opts[:name] || "1"}", JSON.encode!(row))
  end

  defp seat_file(context), do: Path.join(context.dir, "gatehouse/heavy-#{port(context)}")

  # A command that runs `code`: a script file, since the fixture prints its arguments within a limit.
  defp elixir(context, name, code) do
    paths = Enum.map_join(:code.get_path(), " ", &"-pa '#{&1}'")
    file = Path.join(context.dir, "#{name}.sh")
    File.write!(file, "exec elixir #{paths} -e '#{code}'\n")
    "/bin/bash #{file}"
  end

  # The queue's admission in this process: its seat, state directory and CPUs.
  defp admitting(context) do
    Config.put_scoped(:heavy_port, port(context))
    Config.put_scoped(:heavy_runs, 1)
    Config.put_scoped(:host_seats, [])
    Config.put_scoped(:env, %{"XDG_STATE_HOME" => context.dir, "GATEHOUSE_SEAT_CPUS" => "16"})
  end

  describe "testing/FR-1512/S1 a queued run starts beside an idle holder" do
    @describetag scenario: "testing/FR-1512/S1"

    test "it starts and the status names it as the holder's guest", %{tmp_dir: dir} do
      context = seat_queue(dir)
      hold(context, @idle)
      id = enqueue(context, "G")
      guest = assert_started("G")

      {status, 0} = heavy(context, ["status"])
      assert status =~ ~r/^  #{id}  running .*  guest of mix prepush, pid #{System.pid()}$/m
      release(guest)
    end

    test "a run publishes its board, and the guest is inside a run of its own", %{tmp_dir: dir} do
      context = seat_queue(dir)

      holder = """
      Gatehouse.HeavyRun.Board.publishing(
        fn -> #{inspect(@idle)} end,
        fn ->
          {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, #{context.signal}, [:binary, active: false])
          :gen_tcp.send(socket, "A\\n")
          :gen_tcp.recv(socket, 0)
        end
      )
      """

      enqueue_script(context, "exec " <> elixir(context, "holder", holder))
      held = assert_started("A")

      inside = ~s|IO.puts("inside: \#{Gatehouse.HeavyRun.inside?()}")|

      id =
        enqueue_script(context, elixir(context, "inside", inside) <> "; " <> script(context, "G"))

      guest = assert_started("G")

      assert File.read!(Path.join(context.queue, "#{id}.log")) =~ "inside: true"
      assert ticket(context, id)["guest_of"]["label"] =~ "holder.sh"
      release(held)
      release(guest)
    end

    test "the board of a lane run counts its held, waiting and idle" do
      test = self()
      pool = Lanes.slot_pool(cap: 1, idle: fn -> {12, 14} end, free: fn -> nil end)
      [a, b] = for name <- [:a, :b], do: spawn_link(fn -> lane(pool, name, test) end)

      send(a, :take)
      assert_receive {:held, :a}
      send(b, :take)

      assert_receive {:taking, :b}
      assert Lanes.lane_board(pool, [a, b]) == %{running: 1, waiting: 1, idle: 12}

      send(a, :give)
      assert_receive {:held, :b}
      assert_receive {:gave, :a}
      assert Lanes.lane_board(pool, [b]) == %{running: 1, waiting: 0, idle: 12}
    end
  end

  describe "testing/FR-1512/S2 a busy holder keeps the seat" do
    @describetag scenario: "testing/FR-1512/S2"

    test "the queued run waits while four lanes run, and starts once they are down to one",
         %{tmp_dir: dir} do
      context = seat_queue(dir)
      hold(context, %{running: 4, waiting: 0, idle: 12})
      enqueue(context, "G")
      refute_started(6_000)

      board(context, @idle)
      release(assert_started("G"))
    end

    test "a load over the ceiling keeps the queued run back", %{tmp_dir: dir} do
      context = seat_queue(dir)
      load(context, 24)
      hold(context, @idle)
      enqueue(context, "G")
      refute_started(6_000)

      load(context, 23)
      release(assert_started("G"))
    end

    for {why, board} <- [
          {"three running lanes", %{running: 3, waiting: 0, idle: 12}},
          {"a waiting lane", %{running: 1, waiting: 1, idle: 12}},
          {"fewer than half the cores idle", %{running: 1, waiting: 0, idle: 7}},
          {"an unread core count", %{running: 1, waiting: 0, idle: nil}}
        ] do
      test "#{why}", %{tmp_dir: dir} do
        context = queue(dir)
        admitting(context)
        hold(context, unquote(Macro.escape(board)))
        assert HeavyRun.admit_guest("G") == :none
      end
    end

    test "no board, one no holder refreshes, and one of an earlier holder", %{tmp_dir: dir} do
      context = queue(dir)
      admitting(context)
      hold(context, @idle)
      File.rm!(seat_file(context) <> ".board-1")
      assert HeavyRun.admit_guest("G") == :none

      board(context, @idle, ago: 3_600)
      board(context, @idle, token: "earlier", name: "2")
      assert HeavyRun.admit_guest("G") == :none
    end

    test "a second board of the run holds waiting lanes", %{tmp_dir: dir} do
      context = queue(dir)
      admitting(context)
      hold(context, @idle)
      board(context, %{running: 0, waiting: 3, idle: 12}, name: "2")
      assert HeavyRun.admit_guest("G") == :none
    end

    test "a host bound with every host seat held", %{tmp_dir: dir} do
      context = queue(dir)
      admitting(context)
      hold(context, @idle)
      {:ok, host} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
      {:ok, host_port} = :inet.port(host)
      Config.put_scoped(:host_seats, [host_port])
      assert HeavyRun.admit_guest("G") == :none
    end

    test "two running lanes and half the cores idle admit a guest", %{tmp_dir: dir} do
      context = queue(dir)
      admitting(context)
      hold(context, %{running: 2, waiting: 0, idle: 8})
      assert {:ok, _token, release, %{"label" => "mix prepush"}} = HeavyRun.admit_guest("G")
      release.()
    end
  end

  describe "testing/FR-1512/S3 one guest at a time" do
    @describetag scenario: "testing/FR-1512/S3"

    test "a second queued run waits, then starts once the guest ends", %{tmp_dir: dir} do
      context = seat_queue(dir)
      hold(context, @idle)
      enqueue(context, "G")
      guest = assert_started("G")
      enqueue(context, "H")
      refute_started(6_000)

      release(guest)
      release(assert_started("H"))
    end

    test "a guest whose holder ended keeps the count of runs", %{tmp_dir: dir} do
      context = queue(dir)
      admitting(context)
      socket = hold(context, @idle)
      {:ok, _token, release, _holder} = HeavyRun.admit_guest("G")
      assert HeavyRun.admit_guest("H") == :none

      File.rm!(seat_file(context))
      :gen_tcp.close(socket)
      guest_port = port(context) - 2
      assert {:busy, ^guest_port} = HeavyRun.admit("H")
      assert HeavyRun.waits?()
      refute HeavyRun.seat_free?()

      release.()
      assert {:ok, _token, release} = HeavyRun.admit("H")
      release.()
    end
  end

  defp lane(pool, name, test) do
    receive do
      :take ->
        send(pool, {:take, self(), 0})
        send(test, {:taking, name})

        receive do
          :slot -> send(test, {:held, name})
        end
    end

    receive do
      :give ->
        send(pool, {:give, self()})
        send(test, {:gave, name})
    end
  end
end
