defmodule Gatehouse.HeavyRunTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-935, heavy runs on the machine take turns, a light run waits on none;
  # coding-loop/FR-169, each wait for the lock is recorded with its length

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
  """

  @table """
  defmodule Table do
    def base_lanes, do: [{"fake", "", {:script, "./fake.sh"}, []}]
    def split(_name), do: :single
    def named_lanes("fake", _args), do: base_lanes()
  end
  """

  @gate """
  defmodule Gate do
    def steps(_gate) do
      [%Gatehouse.Step{name: "fake", run: fn _ -> File.write!("ran", "") end, fix: {:edit, "x"}}]
    end
  end
  """

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()
    # Its own repository, ignoring every file as the outer one ignores
    # `tmp/`, so the events a run records stay in the test.
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: dir)
    File.write!(Path.join(dir, ".git/info/exclude"), "*\n")

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      # 0, not unset: a queued run's systemd unit fills an unset name from
      # the user manager's environment, where a host puts its bound.
      {"GATEHOUSE_HOST_HEAVY_RUNS", "0"},
      {"GATEHOUSE_HEAVY_RUNS", nil},
      {"GATEHOUSE_TEST_PASSES", nil},
      # A load the test sets (`testing/FR-1348`): 0.5 under any ceiling.
      {"GATEHOUSE_LOADAVG", Path.join(dir, "loadavg")},
      {"GATEHOUSE_SEAT_CPUS", "14"},
      {"GATEHOUSE_LOAD_PER_CPU", nil}
    ]

    File.write!(Path.join(dir, "loadavg"), "0.5 0.5 0.5\n")
    {:ok, port: port, env: env, dir: dir}
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A child prints `booted` once its VM is up and `Gatehouse.HeavyRun` is
  # loaded, and `beam/3` returns only then, so the waits that follow time
  # the heavy-run lock and not a VM boot under load.
  @booted ~s|Code.ensure_loaded!(Gatehouse.HeavyRun)\nIO.puts("booted")\n|

  defp beam(context, script, env \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", @prelude <> @booted <> script]},
        {:cd, context.dir},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    booted(port, [])
    %{port: port, pid: pid}
  end

  defp booted(port, lines) do
    receive do
      {^port, {:data, {:eol, "booted"}}} ->
        :ok

      {^port, {:data, {:eol, line}}} ->
        booted(port, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before booting:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    end
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp run(context, script, env \\ []) do
    System.cmd("elixir", code_path() ++ ["-e", @prelude <> script],
      cd: context.dir,
      env: context.env ++ env,
      stderr_to_stdout: true
    )
  end

  defp holder(context, label, call \\ "hold") do
    beam(context, """
    Gatehouse.HeavyRun.#{call}(#{inspect(label)}, fn ->
      IO.puts("in")
      IO.gets("")
    end)
    """)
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

  defp lines_until(%{port: port} = beam, last, lines \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ last, do: [line | lines], else: lines_until(beam, last, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("exited #{status}:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    after
      60_000 -> flunk("no #{last}:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    end
  end

  defp alive?(pid), do: match?({_, 0}, System.cmd("ps", ["-p", to_string(pid)]))

  defp fake_lane(dir) do
    script = Path.join(dir, "fake.sh")
    File.write!(script, "#!/bin/sh\nmkdir -p tmp\necho ran >> tmp/lane-ran\n")
    File.chmod!(script, 0o755)
  end

  describe "testing/FR-935/S1" do
    @tag subject: "testing/FR-935/S1"
    test "testing/FR-935/S1 a second process waits until the first is out", context do
      first = holder(context, "first")
      assert_in(first)

      second = holder(context, "second")
      refute_in(second, 2_500)

      release(first)
      assert_in(second)
      release(second)
    end

    @tag subject: "testing/FR-935/S1"
    test "testing/FR-935/S1 a caller that raises frees the lock and its record", context do
      {output, 0} =
        run(context, """
        for call <- [:hold, :turn] do
          try do
            apply(Gatehouse.HeavyRun, call, ["x", fn -> raise "boom" end])
          rescue
            RuntimeError -> IO.puts("raised")
          end
        end

        IO.puts(Gatehouse.HeavyRun.hold("x", fn -> "taken again" end))
        IO.puts("token: \#{inspect(System.get_env("GATEHOUSE_HEAVY_RUN"))}")
        """)

      assert output =~ "raised\nraised\ntaken again\ntoken: nil"

      assert context.dir
             |> Path.join("gatehouse/**")
             |> Path.wildcard()
             |> Enum.filter(&File.regular?/1) == []
    end
  end

  describe "testing/FR-935/S2" do
    @tag subject: "testing/FR-935/S2"
    test "testing/FR-935/S2 a waiter prints its holder's label, pid and directory", context do
      first = holder(context, "mix prepush")
      assert_in(first)

      waiter = holder(context, "mix test.lanes --full")
      line = heard(waiter, "is waiting for")

      assert line =~ "mix test.lanes --full is waiting for mix prepush"
      assert line =~ "pid #{first.pid}"
      assert line =~ context.dir

      release(first)
      assert_in(waiter)
      release(waiter)
    end

    @tag subject: "testing/FR-935/S2"
    test "testing/FR-935/S2 a holder with no record, as an old sleeper, is named by port",
         context do
      {:ok, socket} = :gen_tcp.listen(context.port, ip: {127, 0, 0, 1})
      waiter = holder(context, "second")

      assert heard(waiter, "is waiting for") =~ "lsof -nP -iTCP:#{context.port}"

      :gen_tcp.close(socket)
      assert_in(waiter)
      release(waiter)
    end
  end

  describe "testing/FR-935/S3" do
    @tag subject: "testing/FR-935/S3"
    test "testing/FR-935/S3 SIGKILL of the holder frees the lock while its command lives on",
         context do
      killed =
        beam(context, ~S"""
        Gatehouse.HeavyRun.hold("fake heavy", fn ->
          System.cmd("/bin/sh", ["-c", "echo child $$; exec sleep 60"],
            into: IO.stream(:stdio, :line)
          )
        end)
        """)

      "child " <> child = heard(killed, "child ")
      on_exit(fn -> System.cmd("kill", ["-9", child], stderr_to_stdout: true) end)

      waiter = holder(context, "waiter")
      heard(waiter, "is waiting for")

      {_, 0} = System.cmd("kill", ["-9", to_string(killed.pid)])

      assert_in(waiter, 5_000)
      assert alive?(child), "the fake heavy command was left running"
      release(waiter)
    end
  end

  describe "testing/FR-935/S4" do
    @tag subject: "testing/FR-935/S4"
    test "testing/FR-935/S4 a child's hold runs at once, and its turns run one after another",
         context do
      marker = Path.join(context.dir, "inside")

      turn = fn name ->
        """
        Gatehouse.HeavyRun.turn(#{inspect(name)}, fn ->
          case File.mkdir(#{inspect(marker)}) do
            :ok -> IO.puts("#{name} alone")
            {:error, _} -> IO.puts("#{name} OVERLAP")
          end

          System.cmd("sleep", ["1.5"])
          File.rmdir(#{inspect(marker)})
        end)
        """
      end

      nested = ~s|Gatehouse.HeavyRun.hold("nested", fn -> IO.puts("nested in") end)|

      child = fn script ->
        args = code_path() ++ ["-e", script]

        "System.cmd(\"elixir\", #{inspect(args, limit: :infinity, printable_limit: :infinity)}, " <>
          "into: IO.stream(:stdio, :line), stderr_to_stdout: true)"
      end

      run =
        beam(context, """
        Gatehouse.HeavyRun.hold("run", fn ->
          #{child.(nested)}

          [fn -> #{child.(turn.("one"))} end, fn -> #{child.(turn.("two"))} end]
          |> Enum.map(&Task.async/1)
          |> Enum.each(&Task.await(&1, 60_000))

          IO.puts("run out")
        end)
        """)

      lines = lines_until(run, "run out")

      assert Enum.any?(lines, &(&1 =~ "nested in"))
      assert Enum.count(lines, &(&1 =~ "alone")) == 2
      refute Enum.any?(lines, &(&1 =~ "OVERLAP"))
    end

    @tag subject: "testing/FR-935/S4"
    test "testing/FR-935/S4 turns outside any run take the machine's port, one at a time",
         context do
      first = holder(context, "first", "turn")
      assert_in(first)
      assert {:error, :eaddrinuse} = :gen_tcp.listen(context.port, ip: {127, 0, 0, 1})

      second = holder(context, "second", "turn")
      refute_in(second, 2_000)

      release(first)
      assert_in(second)
      release(second)
    end
  end

  describe "testing/FR-935/S5" do
    @tag subject: "testing/FR-935/S5"
    test "testing/FR-935/S5 a token left by a dead holder waits for the next run", context do
      dead = holder(context, "dead")
      assert_in(dead)

      record = Path.join(context.dir, "gatehouse/heavy-#{context.port}")
      %{"token" => token} = record |> File.read!() |> JSON.decode!()
      {_, 0} = System.cmd("kill", ["-9", to_string(dead.pid)])

      next = holder(context, "next")
      assert_in(next)

      orphan =
        beam(
          context,
          ~s|Gatehouse.HeavyRun.turn("orphan", fn -> IO.puts("in") end)|,
          [{"GATEHOUSE_HEAVY_RUN", token}]
        )

      refute_in(orphan, 2_000)
      release(next)
      assert_in(orphan)
    end
  end

  describe "testing/FR-935/S6" do
    for args <- [[], ["--full"]] do
      @tag subject: "testing/FR-935/S6"
      @tag args: args
      test "testing/FR-935/S6 mix test.lanes #{Enum.join(args)} waits", context do
        fake_lane(context.dir)
        first = holder(context, "another run")
        assert_in(first)

        lanes =
          beam(context, """
          #{@table}
          opts = [root: #{inspect(context.dir)}, table: Table, compile: false]
          Gatehouse.Tests.Lanes.main(#{inspect(context.args)}, opts)
          IO.puts("in")
          """)

        refute_in(lanes, 2_500)
        refute File.exists?(Path.join(context.dir, "tmp/lane-ran"))

        release(first)
        assert_in(lanes)
        assert File.read!(Path.join(context.dir, "tmp/lane-ran")) == "ran\n"
      end
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 a dry run and a lane set do not wait", context do
      fake_lane(context.dir)
      first = holder(context, "another run")
      assert_in(first)

      {_, 0} =
        run(context, """
        #{@table}
        opts = [root: #{inspect(context.dir)}, table: Table, compile: false]
        Gatehouse.Tests.Lanes.main(["--dry-run"], opts)
        Gatehouse.Tests.Lanes.main(["--set", "fake"], opts)
        """)

      assert File.read!(Path.join(context.dir, "tmp/lane-ran")) == "ran\n"
      release(first)
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix prepush waits and a run of another gate takes no lock",
         context do
      main = fn gate ->
        """
        #{@gate}
        Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
        Gatehouse.Gates.main(#{inspect(gate)}, gates: Gate)
        IO.puts("in")
        """
      end

      first = holder(context, "another run")
      assert_in(first)

      {_, 0} = run(context, main.(:other))
      File.rm!(Path.join(context.dir, "ran"))
      # The other gate's pass is recorded under the step's input key
      # (testing/FR-1343); without it the prepush must run the step.
      File.rm_rf(Gatehouse.StepKey.store(context.dir))

      prepush = beam(context, main.(:prepush))
      refute_in(prepush, 2_500)
      refute File.exists?(Path.join(context.dir, "ran"))

      release(first)
      assert_in(prepush)
      assert File.exists?(Path.join(context.dir, "ran"))
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix gatehouse.heavy marks its children and exits with their status",
         context do
      heavy = fn command ->
        "Gatehouse.Config.put_override(:root, #{inspect(context.dir)})\n" <>
          "Mix.Tasks.Gatehouse.Heavy.run(#{inspect(["--" | command])})"
      end

      script = ~s(test -n "$GATEHOUSE_HEAVY_RUN" && echo marked)

      assert {output, 0} = run(context, heavy.(["/bin/sh", "-c", script]))
      assert output =~ "marked"
      assert {_, 3} = run(context, heavy.(["/bin/sh", "-c", "exit 3"]))

      assert {output, status} = run(context, heavy.(["no-such-command-here"]))
      assert status != 0
      assert output =~ "no executable"

      assert {output, status} = run(context, heavy.([]))
      assert status != 0
      assert output =~ "usage"
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix gatehouse.heavy waits its turn", context do
      first = holder(context, "another run")
      assert_in(first)

      heavy =
        beam(context, """
        Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
        Mix.Tasks.Gatehouse.Heavy.run(["--", "/bin/sh", "-c", "echo in"])
        """)

      refute_in(heavy, 2_500)
      release(first)
      assert_in(heavy)
    end
  end

  describe "coding-loop/FR-169/S1" do
    @tag subject: "coding-loop/FR-169/S1"
    test "a contended and a free heavy-run lock", context do
      # The test's clock moves only when the waiter would sleep, and the
      # fixture holder lets go once it reads 4,000 ms.
      {output, 0} =
        run(context, """
        {:ok, holder} = :gen_tcp.listen(#{context.port}, ip: {127, 0, 0, 1})
        {:ok, clock} = Agent.start_link(fn -> 0 end)
        now = fn -> Agent.get(clock, & &1) end

        sleep = fn ms ->
          Agent.update(clock, &(&1 + ms))
          if now.() >= 4_000, do: :gen_tcp.close(holder)
        end

        seams = [root: #{inspect(context.dir)}, clock: now, sleep: sleep]
        Gatehouse.HeavyRun.hold("second run", fn -> :ok end, seams)
        Gatehouse.HeavyRun.hold("third run", fn -> :ok end, seams)
        IO.puts("both ran")
        """)

      assert output =~ "both ran"

      waits =
        for event <- Gatehouse.Events.read(context.dir, kind: "wait", with_test: true),
            do: {event["data"]["on"], event["data"]["ms"], event["data"]["holder"]}

      assert waits == [{"heavy_run", 4_000, "second_run"}, {"heavy_run", 0, "third_run"}]
    end
  end

  @light """
  Gatehouse.Tests.Recorder.attach()
  IO.puts("in")
  IO.gets("")
  """

  @precommit """
  defmodule Gate do
    def steps(_gate) do
      [
        %Gatehouse.Step{name: "one", run: fn _ -> IO.puts("one in") end, fix: {:edit, "x"}},
        %Gatehouse.Step{name: "two", run: fn _ -> File.write!("two", "") end, fix: {:edit, "x"}}
      ]
    end
  end

  Gatehouse.Config.put_override(:root, File.cwd!())
  Gatehouse.Gates.main(:precommit, gates: Gate)
  """

  describe "testing/FR-935/S19" do
    @describetag scenario: "testing/FR-935/S19"

    test "a light run starts and a precommit finishes while a heavy run holds the machine",
         context do
      heavy = holder(context, "mix prepush")
      assert_in(heavy)

      light = beam(context, @light)
      assert_in(light, 10_000)
      release(light)

      gate = beam(context, @precommit)
      heard(gate, "one in")
      heard(gate, "two  ")
      assert File.exists?(Path.join(context.dir, "two"))

      release(heavy)
    end
  end

  describe "testing/FR-935/S20" do
    @describetag scenario: "testing/FR-935/S20"

    test "GATEHOUSE_HEAVY_RUNS=2 lets two heavy runs in and makes a third wait", context do
      env = [{"GATEHOUSE_HEAVY_RUNS", "2"}]
      first = beam(context, held("first"), env)
      assert_in(first)
      second = beam(context, held("second"), env)
      assert_in(second)

      third = beam(context, held("third"), env)
      refute_in(third, 2_500)

      release(first)
      assert_in(third)
      release(second)
      release(third)
    end

    test "a child of the second holder is inside its run and a turn waits for the other turn",
         context do
      env = [{"GATEHOUSE_HEAVY_RUNS", "2"}]
      first = beam(context, held("first"), env)
      assert_in(first)
      second = beam(context, held("second"), env)
      assert_in(second)

      record = Path.join(context.dir, "gatehouse/heavy-#{context.port - 2}")
      %{"token" => token} = record |> File.read!() |> JSON.decode!()
      inside = env ++ [{"GATEHOUSE_HEAVY_RUN", token}]

      child = beam(context, ~s|Gatehouse.HeavyRun.hold("child", fn -> IO.puts("in") end)|, inside)
      assert_in(child, 10_000)

      turn = fn -> beam(context, held("turn", "turn"), inside) end
      one = turn.()
      assert_in(one)
      two = turn.()
      refute_in(two, 2_000)
      release(one)
      assert_in(two)
      release(two)
      release(first)
      release(second)
    end

    test "an unset or invalid count is one heavy run", context do
      for value <- [nil, "0", "x", "-1"] do
        env = [{"GATEHOUSE_HEAVY_RUNS", value}]
        first = beam(context, held("first"), env)
        assert_in(first)
        second = beam(context, held("second"), env)
        refute_in(second, 1_500)
        release(first)
        assert_in(second)
        release(second)
      end
    end
  end

  defp held(label, call \\ "hold") do
    """
    Gatehouse.HeavyRun.#{call}(#{inspect(label)}, fn ->
      IO.puts("in")
      IO.gets("")
    end)
    """
  end
end
