defmodule Gatehouse.HeavyRunTurnsTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1094, a run takes as many concurrent scenario turns as the Docker VM can carry

  import ExUnit.CaptureIO

  alias Gatehouse.HeavyRun.Turns

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @gib 1024 * 1024 * 1024
  @lane_slots 4

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"GATEHOUSE_MACHINE_SLOTS", Integer.to_string(@lane_slots)},
      {"XDG_STATE_HOME", dir},
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"GATEHOUSE_HEAVY_RUNS", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_DOCKER_TURNS", nil},
      {"GATEHOUSE_DOCKER_SCENARIO_GIB", nil}
    ]

    {:ok, port: port, env: env, dir: dir, bin: bin}
  end

  defp fake_docker_info(context, memory, cpus) do
    script = Path.join(context.bin, "docker")
    calls = Path.join(context.dir, "docker.calls")

    File.write!(script, """
    #!/bin/sh
    echo "$*" >> #{calls}
    [ "$1" = info ] && echo "#{memory} #{cpus}" && exit 0
    exit 1
    """)

    File.chmod!(script, 0o755)
    calls
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  defp prelude(free) do
    """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:docker_free_bytes, {:ok, #{free}})
    Gatehouse.Config.put_override(:docker_reclaim, fn _args -> "Total reclaimed space: 0B" end)
    """
  end

  defp beam(context, script, env, free \\ 1_000_000_000_000) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", prelude(free) <> script]},
        {:cd, context.dir},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  defp charlists(env) do
    env
    |> Enum.reverse()
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.map(fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp held(call, label) do
    """
    Gatehouse.HeavyRun.#{call}(#{inspect(label)}, fn #{if call == "slot", do: "_env "}->
      IO.puts("in")
      IO.gets("")
    end)
    """
  end

  # A run holding the seat `seat`, and the env its children take to be inside it.
  defp run(context, env, seat \\ 0) do
    run = beam(context, held("hold", "run #{seat}"), env)
    assert_in(run)
    record = Path.join(context.dir, "gatehouse/heavy-#{context.port - 2 * seat}")
    %{"token" => token} = record |> File.read!() |> JSON.decode!()
    env ++ [{"GATEHOUSE_HEAVY_RUN", token}]
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  defp assert_in(%{port: port}, timeout \\ 30_000),
    do: assert_receive({^port, {:data, {:eol, "in"}}}, timeout)

  defp refute_in(%{port: port}, wait), do: refute_receive({^port, {:data, {:eol, "in"}}}, wait)

  defp heard(%{port: port} = beam, text) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      30_000 -> flunk("nothing said #{text}")
    end
  end

  defp turns(context, inside, labels),
    do: Enum.map(labels, &beam(context, held("turn", &1), inside))

  defp held_ports(context) do
    for port <- (context.port - 1)..(context.port + 15), held?(port), do: port
  end

  defp held?(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}) do
      {:error, :eaddrinuse} ->
        true

      {:ok, socket} ->
        :gen_tcp.close(socket)
        false
    end
  end

  describe "testing/FR-1094/S1" do
    @describetag scenario: "testing/FR-1094/S1"

    test "a VM of 16 GiB and 8 CPUs at 6 GiB a scenario lets two in and the third waits",
         context do
      calls = fake_docker_info(context, 16 * @gib, 8)
      inside = run(context, [{"GATEHOUSE_DOCKER_SCENARIO_GIB", "6"}])

      [one, two] = turns(context, inside, ["one", "two"])
      assert_in(one)
      assert_in(two)
      [three] = turns(context, inside, ["three"])
      refute_in(three, 2_500)

      release(one)
      assert_in(three)
      release(two)
      release(three)
      assert File.read!(calls) =~ "info --format"
    end
  end

  describe "testing/FR-1094/S2" do
    @describetag scenario: "testing/FR-1094/S2"

    test "a VM of 4 GiB and 2 CPUs keeps one turn and the waiter names the holder", context do
      fake_docker_info(context, 4 * @gib, 2)
      inside = run(context, [{"GATEHOUSE_DOCKER_SCENARIO_GIB", "1"}])

      first = beam(context, held("turn", "molecule cohost"), inside)
      assert_in(first)
      second = beam(context, held("turn", "molecule kernel_only"), inside)

      assert heard(second, "is waiting for") =~
               "molecule kernel_only is waiting for molecule cohost"

      release(first)
      assert_in(second)
      release(second)
    end

    test "the count's formula" do
      assert Turns.fit({:ok, {4 * @gib, 2}}, 1) == 1
      assert Turns.fit({:ok, {16 * @gib, 8}}, 6) == 2
      assert Turns.fit({:ok, {31 * @gib, 16}}, 6) == 5
      assert Turns.fit({:ok, {31 * @gib, 16}}, 4) == 7
      assert Turns.fit({:ok, {2 * @gib, 16}}, 6) == 1

      assert capture_io(:stderr, fn -> assert Turns.fit({:error, "no docker"}, 6) == 1 end) =~
               "one docker turn, the VM's size is unknown: no docker"

      assert Turns.parse("16672358400 8\n") == {:ok, {16_672_358_400, 8}}
      assert {:error, "unreadable docker info" <> _} = Turns.parse("WARNING: x\n")
    end
  end

  describe "testing/FR-1094/S3" do
    @describetag scenario: "testing/FR-1094/S3"

    test "GATEHOUSE_DOCKER_TURNS=3 on the small VM lets three in at once", context do
      calls = fake_docker_info(context, 4 * @gib, 2)

      inside =
        run(context, [{"GATEHOUSE_DOCKER_SCENARIO_GIB", "1"}, {"GATEHOUSE_DOCKER_TURNS", "3"}])

      beams = turns(context, inside, ["one", "two", "three"])
      Enum.each(beams, &assert_in/1)
      Enum.each(beams, &release/1)
      refute File.exists?(calls)
    end
  end

  describe "testing/FR-1094/S4" do
    @describetag scenario: "testing/FR-1094/S4"

    test "a VM under the disk floor refuses the turn and leaves no turn slot held", context do
      inside = run(context, [{"GATEHOUSE_DOCKER_TURNS", "2"}])
      ports = [context.port + 1, context.port + 2 + @lane_slots]

      refused =
        beam(
          context,
          """
          try do
            Gatehouse.HeavyRun.turn("scenario", fn -> IO.puts("ran") end)
          rescue
            e in Mix.Error -> IO.puts("refused: " <> e.message)
          end

          for port <- #{inspect(ports)} do
            {:ok, socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1})
            :gen_tcp.close(socket)
          end

          IO.puts("free: " <> inspect(File.ls!(#{inspect(Path.join(context.dir, "gatehouse"))}) -- ["seat"]))
          IO.puts("waiters: " <> inspect(Gatehouse.Seat.waiters(Gatehouse.HeavyRun.seat_opts())))
          """,
          inside,
          807_000_000
        )

      assert heard(refused, "refused") =~ "807 MB free, below the 3 GB floor"
      assert heard(refused, "free: ") == ~s|free: ["heavy-#{context.port}"]|
      assert heard(refused, "waiters: ") == "waiters: []"
    end
  end

  describe "testing/FR-1094/S5" do
    @describetag scenario: "testing/FR-1094/S5"

    test "three turn slots and four lane slots taken at once hold seven ports", context do
      inside = run(context, [{"GATEHOUSE_DOCKER_TURNS", "3"}])
      before = held_ports(context)

      lanes = for n <- 1..@lane_slots, do: beam(context, held("slot", "lane #{n}"), [])
      beams = turns(context, inside, ["one", "two", "three"]) ++ lanes
      Enum.each(beams, &assert_in/1)

      assert length(held_ports(context) -- before) == 7
      Enum.each(beams, &release/1)
    end

    test "the second seat's turn slots sit above the first seat's", context do
      env = [{"GATEHOUSE_HEAVY_RUNS", "2"}, {"GATEHOUSE_DOCKER_TURNS", "2"}]
      inside_first = run(context, env)
      inside_second = run(context, env, 1)

      beams =
        turns(context, inside_first, ["a1", "a2"]) ++ turns(context, inside_second, ["b1", "b2"])

      Enum.each(beams, &assert_in/1)
      Enum.each(beams, &release/1)
    end
  end
end
