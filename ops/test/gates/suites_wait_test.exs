# protects: testing/FR-1124 - in a push gate a package's suite lanes wait only
# for the build writers' work on that package and its path dependencies, not
# for the whole `boundary.packages` step.
defmodule Ops.Gates.SuitesWaitTest do
  # The build registry is one per VM, so no other test may see it open.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.{BuildRegistry, Lanes}
  alias Ops.Gates.Runs

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # How long the fake writer holds package B open waiting for A's lane.
  @hold_ms 60_000

  setup %{tmp_dir: tmp_dir} do
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    root = Path.join(tmp_dir, "repo")
    File.mkdir_p!(root)
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    File.write!(Path.join(root, ".gitignore"), "_build/\n")
    File.write!(Path.join(root, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(root, "mix.lock"), "%{}\n")
    package(root, "a")
    package(root, "b")
    package(root, "c", ~s({:b, path: "../b"}))
    # Outside the checkout, so the lanes leave it clean.
    marks = Path.join(tmp_dir, "marks")
    File.mkdir_p!(marks)
    # Each lane's machine slot comes from a heavy port block of the test's
    # own, so the other runs on the machine do not hold A's lane back.
    {:ok, probe} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(probe)
    :gen_tcp.close(probe)
    Gatehouse.Config.put_scoped(:heavy_port, port)
    # Each lane connects here as it starts and sends its name: the fake
    # writer's events.
    {:ok, started} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
    on_exit(fn -> :gen_tcp.close(started) end)
    {:ok, started_port} = :inet.port(started)
    %{root: root, marks: {marks, started, started_port}}
  end

  # A package whose `mix.exs` names the boundary compiler, so coverage lists
  # it, and drops it, since the fixture holds no Boundary dependency. Its
  # test helper writes the time its lane started, then tells the test.
  defp package(root, name, deps \\ "") do
    dir = Path.join(root, "packages/#{name}")
    module = Macro.camelize(name)
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{module}.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :#{name},
          version: "0.1.0",
          compilers: [:boundary | Mix.compilers()] -- [:boundary],
          deps: [#{deps}]
        ]
    end
    """)

    File.write!(Path.join(dir, "lib/#{name}.ex"), "defmodule #{module} do\nend\n")

    File.write!(Path.join(dir, "test/test_helper.exs"), """
    File.write!(
      Path.join(System.fetch_env!("SUITES_WAIT_MARKS"), "#{name}.start"),
      Integer.to_string(System.os_time(:microsecond))
    )

    port = String.to_integer(System.fetch_env!("SUITES_WAIT_STARTED"))
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [])
    :ok = :gen_tcp.send(socket, "#{name}")
    :gen_tcp.close(socket)

    ExUnit.start()
    """)

    File.write!(Path.join(dir, "test/#{name}_test.exs"), """
    defmodule #{module}Test do
      use ExUnit.Case, async: true

      test "the package loads", do: assert(Code.ensure_loaded?(#{module}))
    end
    """)
  end

  # A `boundary.packages` that finishes A and C at once and holds B until
  # A's lane has started (or `@hold_ms` passed), then notes B's end. After
  # A it holds B for three times A's wait (10 to 30 s), so a C lane that does
  # not wait for B starts first.
  defp fake_compile({marks, started, _port}) do
    fn
      "packages/b" = project, _root, _env ->
        ref = make_ref()
        writer = self()
        acceptor = spawn_link(fn -> accept_lanes(started, ref, writer) end)
        {waited_us, _} = :timer.tc(fn -> lane_started(ref, "a", @hold_ms) end)
        grace = (3 * div(waited_us, 1_000)) |> max(10_000) |> min(30_000)
        lane_started(ref, "c", grace)
        Process.unlink(acceptor)
        Process.exit(acceptor, :kill)
        File.write!(Path.join(marks, "b.end"), Integer.to_string(System.os_time(:microsecond)))
        {project, 0, ""}

      project, _root, _env ->
        {project, 0, ""}
    end
  end

  # Turns each lane's connection into a `{ref, {:lane, name}}` message to
  # the fake writer.
  defp accept_lanes(started, ref, target) do
    {:ok, socket} = :gen_tcp.accept(started)
    {:ok, lane} = :gen_tcp.recv(socket, 0, @hold_ms)
    :gen_tcp.close(socket)
    send(target, {ref, {:lane, lane}})
    accept_lanes(started, ref, target)
  end

  # Returns once `name`'s lane has started or `timeout` ms passed.
  defp lane_started(ref, name, timeout) do
    receive do
      {^ref, {:lane, ^name}} -> :started
    after
      timeout -> :timeout
    end
  end

  # The push gate's `boundary.packages` and suites steps, with the needs the
  # prepush gives the suites step among them, under the registry the prepush
  # opens. Returns each mark's time.
  defp push_gate(root, {marks, _started, started_port} = fixture) do
    needs =
      Ops.Gates.list(:prepush)
      |> Enum.find(&(&1.name == "affected"))
      |> Map.fetch!(:needs)
      |> Enum.filter(&(&1 == "boundary.packages"))

    env = [
      {"MIX_ENV", "test"},
      {"SUITES_WAIT_MARKS", marks},
      {"SUITES_WAIT_STARTED", Integer.to_string(started_port)}
    ]

    lanes = for name <- ~w(a c), do: {name, "packages/#{name}", [], env}
    # The writer's compiles take their slots from the node's lane pool,
    # which the machine's load, memory and cores bound; B's fake compile
    # holds its slot while A's waits for one, so that pool is the test's.
    pool = Lanes.slot_pool(units: 8, free: fn -> Integer.pow(2, 40) end, reserve: 0)
    node_pool = Process.whereis(:gatehouse_lane_slots)
    if node_pool, do: Process.unregister(:gatehouse_lane_slots)
    Process.register(pool, :gatehouse_lane_slots)

    steps = [
      %Gatehouse.Step{
        name: "boundary.packages",
        checks: "the fake writer",
        fix: nil,
        run: fn _argv -> Runs.boundary_packages([], root, compile: fake_compile(fixture)) end,
        after: []
      },
      %Gatehouse.Step{
        name: "affected",
        checks: "the lanes of A and C",
        fix: nil,
        run: fn _argv ->
          Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: 0, slots: pool)
        end,
        needs: needs,
        after: []
      }
    ]

    results =
      try do
        BuildRegistry.with_open(root, Runs.build_writers(root), fn ->
          Gatehouse.Gates.run(steps)
        end)
      after
        Process.unregister(:gatehouse_lane_slots)
        Process.exit(pool, :kill)
        if node_pool, do: Process.register(node_pool, :gatehouse_lane_slots)
      end

    for result <- results,
        do: assert(result.status == :ok, "#{result.step.name}: #{inspect(result.message)}")

    for name <- ~w(a.start b.end c.start), into: %{} do
      {name, marks |> Path.join(name) |> File.read!() |> String.to_integer()}
    end
  end

  @tag scenario: "testing/FR-1124/S1"
  test "A's lane starts while boundary.packages still compiles B", ctx do
    times = push_gate(ctx.root, ctx.marks)
    assert times["a.start"] < times["b.end"], "A's lane waited for B's build: #{inspect(times)}"
  end

  @tag scenario: "testing/FR-1124/S2"
  test "C's lane starts only after boundary.packages has finished B", ctx do
    times = push_gate(ctx.root, ctx.marks)
    assert times["c.start"] > times["b.end"], "C's lane started over B's build: #{inspect(times)}"
  end
end
