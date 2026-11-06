defmodule Gatehouse.HeavyRunTest do
  # Sync: each test holds a loopback port it found by closing a probe.
  use ExUnit.Case, async: false

  # protects: testing/FR-935, one heavy run at a time on the machine;
  # coding-loop/FR-169, each wait for the lock is recorded with its length

  @moduletag :tmp_dir
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Application.put_env(:gatehouse, :docker_free_bytes, {:ok, 1_000_000_000_000})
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
    port = free_port()
    # Its own repository, ignoring every file as the outer one ignores
    # `tmp/`, so the events a run records stay in the test.
    {_, 0} = System.cmd("git", ~w(init -q), cd: dir)
    File.write!(Path.join(dir, ".git/info/exclude"), "*\n")

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HEAVY_YIELD", nil},
      {"GATEHOUSE_TEST_PASSES", nil}
    ]

    {:ok, port: port, env: env, dir: dir}
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)

    case :gen_tcp.listen(port + 1, ip: {127, 0, 0, 1}) do
      {:ok, next} ->
        :gen_tcp.close(next)
        port

      {:error, _} ->
        free_port()
    end
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  defp beam(context, script, env \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", @prelude <> script]},
        {:cd, context.dir},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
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
      assert Path.wildcard(Path.join(context.dir, "gatehouse/*")) == []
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
        Application.put_env(:gatehouse, :root, #{inspect(context.dir)})
        Gatehouse.Gates.main(#{inspect(gate)}, gates: Gate)
        IO.puts("in")
        """
      end

      first = holder(context, "another run")
      assert_in(first)

      # Another gate yields between steps (S9); with the yield off it shows it holds nothing.
      {_, 0} = run(context, main.(:other), [{"GATEHOUSE_HEAVY_YIELD", "0"}])
      File.rm!(Path.join(context.dir, "ran"))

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
        "Application.put_env(:gatehouse, :root, #{inspect(context.dir)})\n" <>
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
        Application.put_env(:gatehouse, :root, #{inspect(context.dir)})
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
        %Gatehouse.Step{
          name: "one",
          run: fn _ ->
            IO.puts("one in")
            IO.gets("")
            File.write!("one", "")
          end,
          fix: {:edit, "x"}
        },
        %Gatehouse.Step{name: "two", run: fn _ -> IO.puts("in") end, fix: {:edit, "x"}}
      ]
    end
  end

  Application.put_env(:gatehouse, :root, File.cwd!())
  Gatehouse.Gates.main(:precommit, gates: Gate)
  """

  describe "testing/FR-935/S8" do
    @tag subject: "testing/FR-935/S8"
    test "testing/FR-935/S8 a light run waits for a heavy run and not for another light run",
         context do
      heavy = holder(context, "mix prepush")
      assert_in(heavy)

      first = beam(context, @light)
      second = beam(context, @light)

      line = heard(first, "is waiting for")
      assert line =~ "light run: mix test is waiting for mix prepush"
      assert line =~ "pid #{heavy.pid}"
      assert line =~ context.dir
      heard(second, "is waiting for")
      refute_in(first, 2_000)

      release(heavy)
      assert_in(first)
      assert_in(second)
      release(first)
      release(second)
    end

    @tag subject: "testing/FR-935/S8"
    test "testing/FR-935/S8 a heavy run's child and GATEHOUSE_HEAVY_YIELD=0 do not wait",
         context do
      child =
        beam(context, """
        Gatehouse.HeavyRun.hold("run", fn ->
          Gatehouse.HeavyRun.yield("child")
          IO.puts("in")
        end)
        """)

      assert_in(child, 10_000)

      heavy = holder(context, "mix prepush")
      assert_in(heavy)
      off = beam(context, @light, [{"GATEHOUSE_HEAVY_YIELD", "0"}])
      assert_in(off, 10_000)
      release(off)
      release(heavy)
    end

    @tag subject: "testing/FR-935/S8"
    test "testing/FR-935/S8 a started suite does not stop midway for a later heavy run",
         context do
      {output, 0} =
        run(context, """
        Gatehouse.Tests.Recorder.attach()
        IO.puts("yield=" <> System.get_env("GATEHOUSE_HEAVY_YIELD", "unset"))
        """)

      assert output =~ "yield=0"
    end
  end

  describe "testing/FR-935/S9" do
    @tag subject: "testing/FR-935/S9"
    test "testing/FR-935/S9 a precommit finishes its step and waits before the next", context do
      gate = beam(context, @precommit)
      heard(gate, "one in")

      heavy = holder(context, "mix prepush")
      assert_in(heavy)
      release(gate)

      line = heard(gate, "is waiting for")
      assert line =~ "mix precommit (before two) is waiting for mix prepush"
      assert File.exists?(Path.join(context.dir, "one"))
      refute_in(gate, 2_000)

      release(heavy)
      assert_in(gate)
    end

    @tag subject: "testing/FR-935/S9"
    test "testing/FR-935/S9 with GATEHOUSE_HEAVY_YIELD=0 the next step does not wait", context do
      gate = beam(context, @precommit, [{"GATEHOUSE_HEAVY_YIELD", "0"}])
      heard(gate, "one in")

      heavy = holder(context, "mix prepush")
      assert_in(heavy)
      release(gate)

      assert_in(gate, 10_000)
      release(heavy)
    end
  end
end
