defmodule Gatehouse.Tests.RiskOrderTest do
  @moduledoc """
  Likely failures first (`testing/FR-1073`): the failure record by path in
  `Gatehouse.Tests.Store`, written and cleared by `Gatehouse.Tests.Recorder`,
  and the lanes `Gatehouse.Tests.Risk` ranks, orders and splits.
  """
  use ExUnit.Case, async: true
  # protects: a gate's first lanes hold the files most likely to fail

  alias Gatehouse.Tests.{Affected, Closure, Lanes, Recorder, Risk, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"proj", "", [], []}]

    @impl true
    def split(_name), do: :single

    @impl true
    def at_once, do: 1

    @impl true
    def cases, do: 2

    @impl true
    def partitions, do: 1
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], globals: ["mix.lock"], store: "proj-test-passes"]]
  """

  # A git project at `dir` whose `origin/main` holds `files`.
  defp project!(dir, files) do
    for {path, body} <- Map.put(files, ".gatehouse.exs", @settings) do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end

    for args <- [
          ~w(init -b main -q),
          ~w(add -A),
          ~w(-c user.email=t@t -c user.name=t commit -q -m base),
          ~w(update-ref refs/remotes/origin/main HEAD)
        ],
        do: {_, 0} = System.cmd("git", args, cd: dir)

    dir
  end

  defp module(name, body \\ ":ok"),
    do: "defmodule Proj.#{name} do\n  def go, do: #{body}\nend\n"

  defp test_of(name, uses),
    do:
      "defmodule Proj.#{name}Test do\n  use ExUnit.Case\n  test \"t\", do: Proj.#{uses}.go()\nend\n"

  # The names of the lanes `selection` starts, in start order.
  defp started(root, selection) do
    Table
    |> Lanes.affected_lanes(root, selection)
    |> Lanes.recorded(selection)
    |> Risk.order([])
  end

  defp lane(dir, store, events) do
    run = Path.join(dir, "run-#{System.unique_integer([:positive])}.etf")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: %{}
      })
    )

    {:ok, recorder} = GenServer.start_link(Recorder, run: run)

    for {file, tags, state} <- events do
      GenServer.cast(
        recorder,
        {:test_finished,
         %ExUnit.Test{
           name: :"t#{System.unique_integer([:positive])}",
           module: M,
           tags: Map.put(tags, :file, Path.join(dir, file)),
           state: state
         }}
      )
    end

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
  end

  @tag scenario: "testing/FR-1073/S2"
  test "a pass clears the failure record of the path", %{tmp_dir: dir} do
    store = Path.join(dir, "lagrange-test-passes")
    file = "apps/lagrange/test/a_test.exs"
    failed = {:failed, [{:error, %RuntimeError{}, []}]}

    lane(dir, store, [{file, %{}, nil}, {file, %{}, failed}])
    assert Store.failed?(store, file)
    refute Store.failed?(store, "apps/lagrange/test/b_test.exs")

    lane(dir, store, [{file, %{}, nil}])
    refute Store.failed?(store, file)

    graph = %Closure.Graph{root: dir, settings: Gatehouse.Tests.Settings.build(dir, [])}
    assert Risk.ranks(graph, [], store, [file]) == %{file => :last}
  end

  @tag scenario: "testing/FR-1073/S1"
  test "last run's failure goes first", %{tmp_dir: dir} do
    names = for n <- 0..9, do: "T#{n}"

    root =
      project!(
        dir,
        Map.new(names, &{"test/#{String.downcase(&1)}_test.exs", test_of(&1, "Base")})
        |> Map.put("lib/base.ex", module("Base"))
      )

    graph = Closure.build(root, ports: %{})
    store = Store.default(root)
    Store.record_failure(store, "test/t7_test.exs", "plain")

    # Each file is long enough to stay an item of its own beside the floor of `testing/FR-1331`.
    for n <- 0..9, do: Store.record_duration(store, "test/t#{n}_test.exs", :plain, 30_000)

    [first | rest] = started(root, Affected.selection(graph, store, graph.tests))

    assert {_name, "", args, _env} = first
    assert "test/t7_test.exs" in args
    assert length(Enum.filter(args, &String.ends_with?(&1, ".exs"))) == 1

    others =
      Enum.flat_map(rest, fn {_, "", args, _} ->
        Enum.filter(args, &String.ends_with?(&1, ".exs"))
      end)

    assert length(others) == 9
    refute "test/t7_test.exs" in others
  end

  @tag scenario: "testing/FR-1073/S3"
  test "nearer the change goes earlier", %{tmp_dir: dir} do
    root =
      project!(dir, %{
        "mix.lock" => "%{}\n",
        "lib/a.ex" => module("A"),
        "lib/b.ex" => module("B", "Proj.A.go()"),
        "lib/c.ex" => module("C"),
        "test/far_test.exs" => test_of("Far", "C"),
        "test/near_test.exs" => test_of("Near", "B"),
        "test/direct_test.exs" => test_of("Direct", "A")
      })

    File.write!(Path.join(root, "lib/a.ex"), module("A", ":changed"))
    File.write!(Path.join(root, "mix.lock"), "%{changed: true}\n")

    graph = Closure.build(root, ports: %{})
    store = Store.default(root)

    # Longest first alone would start them the other way round; none is a long pole (`testing/FR-1360`).
    for {test, ms} <- [{"direct", 40_000}, {"near", 50_000}, {"far", 60_000}],
        do: Store.record_duration(store, "test/#{test}_test.exs", :plain, ms)

    selection = Affected.selection(graph, store, graph.tests)

    assert selection.ranks == %{
             "test/direct_test.exs" => 1,
             "test/near_test.exs" => 2,
             "test/far_test.exs" => :last
           }

    assert root |> started(selection) |> Enum.map(&Enum.at(elem(&1, 2), -1)) ==
             ~w(test/direct_test.exs test/near_test.exs test/far_test.exs)
  end

  test "the changed files are taken against the base the project names", %{tmp_dir: dir} do
    root = project!(dir, %{"lib/a.ex" => module("A"), "lib/b.ex" => module("B")})
    File.write!(Path.join(root, "lib/a.ex"), module("A", ":changed"))
    settings = String.replace_prefix(@settings, "[", "[base: \"trunk\", ")
    File.write!(Path.join(root, ".gatehouse.exs"), settings)

    for args <- [
          ~w(add -A),
          ~w(-c user.email=t@t -c user.name=t commit -q -m trunk),
          ~w(branch trunk)
        ],
        do: {_, 0} = System.cmd("git", args, cd: root)

    File.write!(Path.join(root, "lib/b.ex"), module("B", ":changed"))

    assert root |> Risk.changed() |> Enum.map(&Path.basename/1) == ["b.ex"]
  end

  # A lane runner in its own BEAM at one lane at a time, one script lane per
  # argument, on slot ports moved by GATEHOUSE_HEAVY_PORT.
  @runner """
  Application.ensure_all_started(:mix)

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
    def at_once, do: 1
  end

  lanes = for script <- System.argv(), do: {Path.basename(script, ".sh"), "", {:script, script}, []}
  Gatehouse.Tests.Lanes.run(lanes, nil, root: File.cwd!(), table: Table, compile: false)
  IO.puts("in")
  """

  # The runner's root is a repository of its own, so its store and its
  # clean-checkout check never read the checkout the suite runs in.
  defp runner(dir, scripts, extra \\ []) do
    Gatehouse.GitFixture.repo!(dir, %{})
    port = Gatehouse.Ports.free_block(3)

    env =
      [
        {"GATEHOUSE_HEAVY_PORT", port},
        {"GATEHOUSE_MACHINE_SLOTS", 1},
        {"XDG_STATE_HOME", dir},
        {"GATEHOUSE_HEAVY_RUN", nil},
        {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
        {"GATEHOUSE_MACHINE_SLOT", nil},
        {"GATEHOUSE_TEST_PASSES", nil},
        {"GATEHOUSE_KEEP_GOING", "0"}
      ] ++ extra

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    {out, status} =
      System.cmd("elixir", code_path ++ ["-e", @runner | scripts],
        cd: dir,
        env: Enum.map(env, fn {k, v} -> {k, v && to_string(v)} end),
        stderr_to_stdout: true
      )

    {out, status}
  end

  defp lane_script(dir, name, body \\ "") do
    path = Path.join(dir, name <> ".sh")
    File.write!(path, "#!/bin/sh\nmkdir -p tmp\necho #{name} >> tmp/started\n" <> body)
    File.chmod!(path, 0o755)
    "./" <> name <> ".sh"
  end

  # Under the runner repository's `tmp`, which its clean-checkout check allows.
  defp started_order(dir), do: dir |> Path.join("tmp/started") |> File.read!() |> String.split()

  @tag timeout: 120_000
  @tag subject: "Gatehouse.Tests.Lanes/starts-lanes-in-list-order"
  test "at one lane at a time the lanes start in their listed order", %{tmp_dir: dir} do
    names = ~w(first second third fourth fifth sixth)
    scripts = for name <- names, do: lane_script(dir, name)

    assert {out, 0} = runner(dir, scripts)
    assert out =~ ~r/^in$/m
    assert started_order(dir) == names
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1073/S4"
  test "the first failure stops new lanes", %{tmp_dir: dir} do
    stopped = Path.join(dir, "stopped")
    File.mkdir_p!(stopped)

    scripts = [
      lane_script(stopped, "red", "exit 1\n"),
      lane_script(stopped, "two"),
      lane_script(stopped, "three")
    ]

    assert {out, status} = runner(stopped, scripts)
    assert status != 0
    assert out =~ "the suite failed in: red"
    assert out =~ ~r/not started after the first failure.*: two, three/
    assert started_order(stopped) == ["red"]

    going = Path.join(dir, "going")
    File.mkdir_p!(going)

    scripts = [
      lane_script(going, "red", "exit 1\n"),
      lane_script(going, "two"),
      lane_script(going, "three")
    ]

    assert {out, status} = runner(going, scripts, [{"GATEHOUSE_KEEP_GOING", "1"}])
    assert status != 0
    refute out =~ "not started"
    assert started_order(going) == ~w(red two three)
  end

  @tag subject: "Gatehouse.Tests.Risk/gate-lane-split-by-rank"
  test "a gate lane splits by rank and starts after the plain lanes of its rank", %{
    tmp_dir: dir
  } do
    run = Path.join(dir, "run.etf")

    ranks = %{
      Path.join(dir, "pkg/test/x_test.exs") => 0,
      Path.join(dir, "pkg/test/y_test.exs") => 3
    }

    File.write!(run, :erlang.term_to_binary(%{root: dir, ranks: ranks}))
    env = [{"GATEHOUSE_TEST_PASSES", run}]
    plain = {"pkg", "pkg", ["test/x_test.exs"], env}
    tier = {"tier", "pkg", ["--only", "docker", "test/y_test.exs", "test/x_test.exs"], env}

    assert Risk.order([plain], [tier]) == [
             plain,
             {"tier-r0", "pkg", ["--only", "docker", "test/x_test.exs"], env},
             {"tier-r3", "pkg", ["--only", "docker", "test/y_test.exs"], env}
           ]

    assert Risk.after_lanes(Risk.order([plain], [tier])) == [nil, nil, 1]
  end

  @tag subject: "Gatehouse.Tests.Store/failure-record-per-part"
  test "a split file's failed part stays recorded until that part passes", %{tmp_dir: dir} do
    store = Path.join(dir, "lagrange-test-passes")
    file = "apps/lagrange/test/mixed_test.exs"
    global = %{machine_global: true}

    lane(dir, store, [{file, global, {:failed, []}}, {file, %{}, {:excluded, "plain"}}])
    lane(dir, store, [{file, %{}, nil}, {file, global, {:excluded, "machine_global"}}])
    assert Store.failed?(store, file)

    lane(dir, store, [{file, global, nil}])
    refute Store.failed?(store, file)
  end

  @tag subject: "Gatehouse.Tests.Store/failure-record-in-tier-store"
  test "a tier store keeps its own failure record beside it", %{tmp_dir: dir} do
    tier = Path.join([dir, "lagrange-test-tiers", "integration_docker"])
    plain = Path.join(dir, "lagrange-test-passes")
    file = "packages/lagrange_host/test/scenario_test.exs"

    lane(dir, tier, [{file, %{}, {:failed, []}}])
    assert Store.failed?(tier, file)
    refute Store.failed?(plain, file)
  end
end
