defmodule Gatehouse.GateSlotTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1181, gate runs on one machine take a slot from one pool; testing/FR-1208, a light command has slots of its own;
  # testing/FR-1317, a gate run waiting for a gate slot before compiling is served in arrival order;
  # testing/FR-1348, a gate slot is not taken over the load ceiling while another slot is held;
  # testing/FR-1408, light slots hold while a heavy run is aged; testing/FR-1409, the pool reads the five-minute load

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
  @gib 1024 * 1024 * 1024

  setup %{tmp_dir: dir} do
    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.heavy_port())},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_GATE_SLOTS", "1"},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      # A load the test sets (`testing/FR-1348`): 0.5 under any ceiling.
      {"GATEHOUSE_LOADAVG", Path.join(dir, "loadavg")},
      {"GATEHOUSE_SEAT_CPUS", "14"},
      {"GATEHOUSE_LOAD_PER_CPU", nil}
    ]

    File.write!(Path.join(dir, "loadavg"), "0.5 0.5 0.5\n")
    {:ok, env: env, dir: dir}
  end

  defp start(context, executable, args, env, dir \\ nil) do
    port =
      Port.open({:spawn_executable, System.find_executable(executable)}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, args},
        {:cd, dir || context.dir},
        {:env, charlists(context.env ++ env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  defp script(context, body, env \\ []) do
    start(context, "elixir", ["-e", "Code.require_file(#{inspect(@source)})\n" <> body], env)
  end

  defp holder(context, label, opts \\ [], env \\ []) do
    script(
      context,
      """
      Gatehouse.GateSlot.hold(#{inspect(label)}, fn ->
        IO.puts("token: " <> System.get_env("GATEHOUSE_GATE_SLOT", ""))
        IO.puts("in")
        IO.gets("")
      end, #{inspect(opts)})
      """,
      env
    )
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  defp assert_in(%{port: port}, timeout \\ 30_000),
    do: assert_receive({^port, {:data, {:eol, "in"}}}, timeout)

  defp refute_in(%{port: port}, wait), do: refute_receive({^port, {:data, {:eol, "in"}}}, wait)

  defp heard(%{port: port} = beam, text, timeout \\ 30_000) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text, timeout)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      timeout -> flunk("nothing said #{text}")
    end
  end

  defp exited(%{port: port}) do
    assert_receive {^port, {:exit_status, status}}, 30_000
    status
  end

  describe "testing/FR-1181/S1" do
    @tag subject: "testing/FR-1181/S1"
    test "testing/FR-1181/S1 a free slot runs at once and a raise frees it", context do
      raiser = script(context, ~s|Gatehouse.GateSlot.hold("a", fn -> raise "boom" end)|)
      assert exited(raiser) != 0

      second = holder(context, "b")
      assert_in(second)
      release(second)
      assert exited(second) == 0

      assert Path.wildcard(Path.join(context.dir, "gatehouse/*")) --
               [Path.join(context.dir, "gatehouse/gate-peaks")] == []
    end
  end

  describe "testing/FR-1181/S2" do
    @tag subject: "testing/FR-1181/S2"
    test "testing/FR-1181/S2 a waiter prints one line naming each holder, then runs", context do
      first = holder(context, "mix precommit")
      assert_in(first)

      waiter = holder(context, "mix test.affected")
      line = heard(waiter, "waits")

      assert line =~ "gate slot: mix test.affected waits, all 1 held: mix precommit"
      assert line =~ "pid #{first.pid}"
      assert line =~ context.dir
      refute_in(waiter, 1_500)
      refute_received {_, {:data, {:eol, "gate slot:" <> _}}}

      release(first)
      assert_in(waiter)
      release(waiter)
    end
  end

  describe "testing/FR-1181/S3" do
    @tag subject: "testing/FR-1181/S3"
    test "testing/FR-1181/S3 a holder killed with SIGKILL frees its slot at once", context do
      first = holder(context, "first")
      assert_in(first)
      waiter = holder(context, "second")
      heard(waiter, "waits")

      System.cmd("kill", ["-9", to_string(first.pid)])
      assert_in(waiter, 5_000)
      release(waiter)
    end
  end

  describe "testing/FR-1181/S4" do
    @tag subject: "testing/FR-1181/S4"
    test "testing/FR-1181/S4 a holder's child and a heavy run's process take no slot",
         context do
      inner =
        ~s|Code.require_file(#{inspect(@source)}); Gatehouse.GateSlot.hold("inner", fn -> IO.puts("inner ran") end)|

      parent =
        script(context, """
        Gatehouse.GateSlot.hold("outer", fn ->
          {out, 0} = System.cmd("elixir", ["-e", #{inspect(inner)}], stderr_to_stdout: true)
          IO.write(out)
          IO.puts("in")
          IO.gets("")
        end)
        """)

      assert heard(parent, "inner ran") == "inner ran"
      assert_in(parent)

      heavy = holder(context, "inside a heavy run", [], [{"GATEHOUSE_HEAVY_RUN", "seat"}])
      assert_in(heavy, 10_000)
      release(heavy)
      release(parent)
    end

    @tag subject: "testing/FR-1181/S4"
    test "testing/FR-1181/S4 a process its dead holder started waits like any other", context do
      dead = holder(context, "dead")
      token = heard(dead, "token: ") |> String.replace_prefix("token: ", "")
      assert_in(dead)
      System.cmd("kill", ["-9", to_string(dead.pid)])

      other = holder(context, "other")
      assert_in(other)

      orphan = holder(context, "orphan", [], [{"GATEHOUSE_GATE_SLOT", token}])
      heard(orphan, "waits")
      refute_in(orphan, 1_000)

      release(other)
      assert_in(orphan)
      release(orphan)
    end
  end

  describe "testing/FR-1181/S5" do
    @tag subject: "testing/FR-1181/S5"
    test "testing/FR-1181/S5 GATEHOUSE_GATE_SLOTS=2 lets two in and makes a third wait",
         context do
      env = [{"GATEHOUSE_GATE_SLOTS", "2"}]
      first = holder(context, "first", [], env)
      second = holder(context, "second", [], env)
      assert_in(first)
      assert_in(second)

      third = holder(context, "third", [], env)
      assert heard(third, "waits") =~ "all 2 held"
      refute_in(third, 1_000)

      release(first)
      assert_in(third)
      release(second)
      release(third)
    end

    @tag subject: "testing/FR-1181/S5"
    test "testing/FR-1181/S5 unset, 0 or not an integer derive the pool from cores and memory",
         context do
      derived = [
        {14, 17 * @gib, 2},
        {14, 40 * @gib, 3},
        {64, 100 * @gib, 16},
        {2, 100 * @gib, 1},
        {14, 1 * @gib, 1},
        {16, nil, 4}
      ]

      cases =
        for setting <- [nil, "0", "two"],
            {cores, free, want} <- derived,
            do: {cores, free, setting, want}

      counts =
        script(context, """
        for {cores, free, setting, want} <- #{inspect(cases ++ [{2, 0, "5", 5}])} do
          IO.puts("count \#{inspect({cores, free, setting})} \#{Gatehouse.GateSlot.count(cores, free, setting)} want \#{want}")
        end
        IO.puts("counted")
        """)

      lines = Enum.map(1..(length(cases) + 1), fn _ -> heard(counts, "count {") end)
      assert heard(counts, "counted")

      for line <- lines do
        [_, got, want] = Regex.run(~r/ (\d+) want (\d+)$/, line)
        assert got == want, line
      end
    end
  end

  describe "testing/FR-1181/S5 macOS memory" do
    @tag subject: "testing/FR-1181/S5"
    test "testing/FR-1181/S5 macOS counts free, inactive, speculative and purgeable pages",
         context do
      out = """
      Mach Virtual Memory Statistics: (page size of 16384 bytes)
      Pages free:                                   100000.
      Pages active:                                 789346.
      Pages inactive:                               200000.
      Pages speculative:                             30000.
      Pages wired down:                             300076.
      Pages purgeable:                                4000.
      """

      reading =
        script(context, """
        IO.puts("bytes \#{Gatehouse.GateSlot.vm_stat_bytes(#{inspect(out)})}")
        """)

      assert heard(reading, "bytes ") == "bytes #{(100_000 + 200_000 + 30_000 + 4_000) * 16_384}"
    end
  end

  describe "testing/FR-1181/S6" do
    @tag subject: "testing/FR-1181/S6"
    test "testing/FR-1181/S6 a heavy command leaves one slot to light ones", context do
      env = [{"GATEHOUSE_GATE_SLOTS", "2"}]
      first = holder(context, "mix prepush", [heavy: true], env)
      assert_in(first)

      second = holder(context, "mix gatehouse.handback", [heavy: true], env)
      assert heard(second, "waits") =~ "all 1 held: mix prepush"

      light = holder(context, "mix precommit", [], env)
      assert_in(light)
      refute_in(second, 500)

      release(first)
      assert_in(second)
      release(second)
      release(light)
    end
  end

  describe "testing/FR-1208" do
    @tag subject: "testing/FR-1208/S1"
    test "testing/FR-1208/S1 a light command has slots of its own beside a full gate pool",
         context do
      heavy = holder(context, "mix prepush", heavy: true)
      assert_in(heavy)

      first = holder(context, "mix openspec.check", light: true)
      assert_in(first)
      second = holder(context, "mix openspec.check", light: true)
      assert_in(second)

      third = holder(context, "mix openspec.check", light: true)
      assert heard(third, "waits") =~ "all 2 held: mix openspec.check"

      release(first)
      assert_in(third)
      release(heavy)
      release(second)
      release(third)
    end
  end

  describe "testing/FR-1181/S7" do
    @tag subject: "testing/FR-1181/S7"
    test "testing/FR-1181/S7 an alias waits for its slot before it compiles", context do
      project = Path.join(context.dir, "scratch")
      File.mkdir_p!(Path.join(project, "lib"))
      File.write!(Path.join(project, "lib/scratch.ex"), "defmodule Scratch do\nend\n")

      File.write!(Path.join(project, "mix.exs"), """
      Code.require_file(#{inspect(@source)})

      defmodule Scratch.MixProject do
        use Mix.Project

        def project do
          [app: :scratch, version: "0.1.0", aliases: [build: Gatehouse.GateSlot.alias("compile")]]
        end
      end
      """)

      first = holder(context, "first")
      assert_in(first)

      env = [{"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}]
      build = start(context, "mix", ["build"], env, project)
      assert heard(build, "waits") =~ "gate slot: mix compile waits"
      refute_receive {_, {:data, {:eol, "Compil" <> _}}}, 1_500
      refute File.exists?(Path.join(project, "_build"))

      release(first)
      assert exited(build) == 0
      assert File.exists?(Path.join(project, "_build/dev/lib/scratch/ebin/Elixir.Scratch.beam"))
    end
  end

  describe "a gate command stopped by SIGTERM" do
    test "a waiter and a holder stopped by SIGTERM exit 143, and the slot frees", context do
      first = holder(context, "first")
      assert_in(first)
      waiter = holder(context, "second")
      heard(waiter, "waits")

      System.cmd("kill", ["-TERM", to_string(waiter.pid)])

      assert heard(waiter, "SIGTERM") =~
               "gate slot: second stopped by SIGTERM; exiting 143, terminated while waiting for the seat"

      assert exited(waiter) == 143

      third = holder(context, "third")
      heard(third, "waits")
      System.cmd("kill", ["-TERM", to_string(first.pid)])
      assert exited(first) == 143
      assert_in(third, 5_000)
      release(third)
      assert exited(third) == 0
    end
  end

  @retry "GATEHOUSE_GATE_SLOT_RETRY_MS"

  # The beam of `beams` that says "in" first.
  defp first_in(beams, timeout \\ 10_000) do
    receive do
      {port, {:data, {:eol, "in"}}} when is_port(port) ->
        Enum.find(beams, &(&1.port == port)) || first_in(beams, timeout)
    after
      timeout -> flunk("none of #{length(beams)} waiters came in")
    end
  end

  defp tickets(dir), do: Path.wildcard(Path.join(dir, "gatehouse/gate-arrivals-*/*"))

  defp ticket?(dir, %{pid: pid}), do: Enum.any?(tickets(dir), &String.ends_with?(&1, "-#{pid}"))

  describe "testing/FR-1317/S1" do
    @tag subject: "testing/FR-1317/S1"
    test "testing/FR-1317/S1 waiters take a freed slot in arrival order", context do
      first = holder(context, "first")
      assert_in(first)

      a = holder(context, "a")
      heard(a, "waits")
      b = holder(context, "b")
      heard(b, "waits")
      c = holder(context, "c", [], [{@retry, "10"}])
      heard(c, "waits")

      release(first)
      assert first_in([a, b, c]) == a
      release(a)
      assert first_in([b, c]) == b
      release(b)
      assert first_in([c]) == c
      release(c)
      assert exited(c) == 0
      assert tickets(context.dir) == []
    end
  end

  describe "testing/FR-1317/S2" do
    @tag subject: "testing/FR-1317/S2"
    test "testing/FR-1317/S2 a dead waiter leaves the line", context do
      first = holder(context, "first")
      assert_in(first)
      a = holder(context, "a")
      heard(a, "waits")
      b = holder(context, "b")
      heard(b, "waits")
      assert ticket?(context.dir, a)

      System.cmd("kill", ["-9", to_string(a.pid)])
      release(first)
      assert_in(b, 2_000)
      refute ticket?(context.dir, a)
      release(b)
    end
  end

  describe "testing/FR-1317/S3" do
    @tag subject: "testing/FR-1317/S3"
    test "testing/FR-1317/S3 a heavy waiter does not block a port it cannot use", context do
      env = [{"GATEHOUSE_GATE_SLOTS", "2"}]
      shared = holder(context, "shared", [], env)
      assert_in(shared)
      gate_only = holder(context, "gate only", [], env)
      assert_in(gate_only)

      heavy = holder(context, "mix prepush", [heavy: true], env)
      heard(heavy, "waits")
      gate = holder(context, "mix precommit", [], env)
      heard(gate, "waits")

      release(gate_only)
      assert first_in([heavy, gate]) == gate
      refute_in(heavy, 1_000)

      release(shared)
      assert_in(heavy)
      release(heavy)
      release(gate)
    end
  end

  describe "testing/FR-1317/S4" do
    @tag subject: "testing/FR-1317/S4"
    test "testing/FR-1317/S4 an unwritable ticket directory leaves the run unordered", context do
      first = holder(context, "first")
      assert_in(first)

      locked = Path.join(context.dir, "locked")
      File.mkdir_p!(locked)
      File.chmod!(locked, 0o555)
      on_exit(fn -> File.chmod(locked, 0o755) end)

      waiter = holder(context, "waiter", [], [{"XDG_STATE_HOME", locked}])
      line = heard(waiter, "cannot order waiters")
      assert line =~ Path.join(locked, "gatehouse")
      heard(waiter, "waits")
      refute_receive {_, {:data, {:eol, "gate slot: cannot order" <> _}}}, 1_500

      release(first)
      assert_in(waiter)
      release(waiter)
      assert exited(waiter) == 0
    end
  end

  describe "testing/FR-1317/S5" do
    @tag subject: "testing/FR-1317/S5"
    # testing/FR-1616: it now moves before it joins the line at all.
    test "testing/FR-1317/S5 a waiter that moves to the loop host leaves the line", context do
      lane = offload_lane(context.dir)
      first = holder(context, "first")
      assert_in(first)

      a =
        start(
          context,
          "elixir",
          [
            "-e",
            """
            Code.require_file(#{inspect(@source)})
            Gatehouse.GateSlot.hold("mix gatehouse.run precommit", fn -> IO.puts("local run") end,
              offload: true, load: fn -> 0.0 end, cores: 4)
            """
          ],
          lane.env,
          lane.dir
        )

      assert heard(a, "goes to loop@host first")
      refute ticket?(context.dir, a)
      b = holder(context, "b", [], [{@retry, "5000"}])
      heard(b, "waits")
      assert ticket?(context.dir, b)

      release(first)
      assert_in(b, 10_000)
      File.write!(Path.join(context.dir, "go"), "")
      assert exited(a) == 0
      release(b)
    end
  end

  # A lane whose precommit may move to `loop@host`, a stub `ssh` that starts its run and passes
  # once `go` exists in `dir`.
  defp offload_lane(dir) do
    lane = Path.join(dir, "lane")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(lane)
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "ssh"), """
    #!/bin/sh
    cat > /dev/null
    echo "lane-gate: seat 1 of demo runs tree 0000"
    i=0; until [ -e "#{dir}/go" ] || [ $i -ge 600 ]; do sleep 0.1; i=$((i+1)); done
    exit 0
    """)

    File.chmod!(Path.join(bin, "ssh"), 0o755)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [handback: [host: "loop@host", path: "/home/loop/prepush/demo", remote: "server"], tests: [offload_wait: 5]]
    """)

    git = [
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"GIT_AUTHOR_NAME", "t"},
      {"GIT_AUTHOR_EMAIL", "t@t"},
      {"GIT_COMMITTER_NAME", "t"},
      {"GIT_COMMITTER_EMAIL", "t@t"}
    ]

    for args <- [
          ~w(init -q --initial-branch=main),
          ~w(add .gatehouse.exs),
          ~w(commit -q -m base),
          ["remote", "add", "server", lane]
        ] do
      {_, 0} = System.cmd("git", args, cd: lane, env: git, stderr_to_stdout: true)
    end

    env = git ++ [{"GATEHOUSE_LOCAL_ONLY", nil}, {"PATH", bin <> ":" <> System.get_env("PATH")}]
    %{dir: lane, env: env}
  end

  describe "testing/FR-1348/S3" do
    @tag subject: "testing/FR-1348/S3"
    test "testing/FR-1348/S3 over the ceiling no slot is taken while one is held", context do
      context = %{context | env: context.env ++ [{"GATEHOUSE_GATE_SLOTS", "3"}]}
      first = holder(context, "first")
      assert_in(first)

      File.write!(Path.join(context.dir, "loadavg"), "25 25 25\n")
      waiter = holder(context, "mix precommit")
      line = heard(waiter, "waits")

      assert line =~
               "gate slot: mix precommit waits: load 25 over ceiling 21, and a slot of the pool is held"

      refute_in(waiter, 2_000)

      release(first)
      assert exited(first) == 0
      assert_in(waiter)
      release(waiter)
    end
  end

  describe "testing/FR-1409/S4" do
    @tag subject: "testing/FR-1409/S4"
    test "testing/FR-1409/S4 the pool reads the five-minute figure", context do
      # 16 CPUs at 1.5 per CPU: a ceiling of 24, under the one-minute 26.1.
      env = [{"GATEHOUSE_GATE_SLOTS", "3"}, {"GATEHOUSE_SEAT_CPUS", "16"}]
      context = %{context | env: context.env ++ env}
      first = holder(context, "first")
      assert_in(first)

      File.write!(Path.join(context.dir, "loadavg"), "26.10 22.40 21.00 3/900 1234\n")
      second = holder(context, "mix precommit")
      assert_in(second)

      release(second)
      release(first)
      assert exited(second) == 0
      assert exited(first) == 0
    end
  end

  # An aged heavy run of a queue of this account, published `ago` seconds back.
  defp aged(context, id, waited, ago \\ 0) do
    now = System.os_time(:second)
    dir = Path.join(context.dir, "gatehouse/queue-#{Gatehouse.Ports.heavy_port()}")
    File.mkdir_p!(dir)

    File.write!(
      Path.join(dir, "aged.json"),
      JSON.encode!(%{"id" => id, "load_wait_since" => now - waited, "refreshed" => now - ago})
    )
  end

  describe "testing/FR-1408/S3" do
    @tag subject: "testing/FR-1408/S3"
    test "testing/FR-1408/S3 an aged run holds new slots while one is held", context do
      env = [{"GATEHOUSE_GATE_SLOTS", "3"}, {"GATEHOUSE_SEAT_CPUS", "16"}]
      context = %{context | env: context.env ++ env}
      File.write!(Path.join(context.dir, "loadavg"), "22 22 22\n")
      aged(context, "r7", 1000)

      first = holder(context, "first")
      assert_in(first)

      waiter = holder(context, "mix precommit")
      line = heard(waiter, "waits")

      # The wait counts on while the waiter boots.
      assert line =~
               ~r/^gate slot: mix precommit waits: heavy run r7 has waited 10\d\d s on the load, and a slot of the pool is held$/

      refute_in(waiter, 2_000)

      release(first)
      assert exited(first) == 0
      assert_in(waiter)
      release(waiter)
      assert exited(waiter) == 0
    end

    test "a publication refreshed over 60 s ago holds nothing", context do
      context = %{context | env: context.env ++ [{"GATEHOUSE_GATE_SLOTS", "3"}]}
      aged(context, "r7", 1000, 90)

      first = holder(context, "first")
      assert_in(first)
      second = holder(context, "mix precommit")
      assert_in(second)

      release(second)
      release(first)
      assert exited(second) == 0
      assert exited(first) == 0
    end
  end
end
