defmodule Gatehouse.BudgetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Budget

  @gb 1024 * 1024 * 1024

  defp inputs(overrides) do
    Map.merge(
      %{cpus: 14, total: 16 * @gb, available: 9 * @gb, docker: nil, db_connections: nil},
      overrides
    )
  end

  @tag scenario: "testing/FR-901/S1"
  test "memory bounds the lanes before CPU does, and the cases spread over them" do
    plan = Budget.plan(inputs(%{}), cost: div(3 * @gb, 2), reserve: 2 * @gb)

    assert %{units: 4, cases: 5} = plan
    assert plan.reason =~ "lanes 4 (mem-bound: 9.0 GB free - 2.0 GB reserve / 1.5 GB per lane)"
    assert plan.reason =~ "cases 5 each of 21"
  end

  test "with room to spare CPU bounds the lanes at four cases each at least" do
    plan = Budget.plan(inputs(%{available: 64 * @gb}), cost: @gb, reserve: 2 * @gb)
    assert %{units: 5, cases: 4} = plan
    assert plan.reason =~ "cpu-bound"
  end

  @tag scenario: "testing/FR-901/S4"
  test "a busy CPU bounds the lanes by its idle share, not by its schedulers" do
    plan = Budget.plan(inputs(%{available: 64 * @gb, idle: 0.5}), cost: @gb, reserve: 2 * @gb)
    assert %{units: 2, cases: 5} = plan
    assert plan.reason =~ "7 of 14 schedulers idle, 10 cases"
  end

  test "the Docker VM, the DB's connections and the lanes to run bound it too" do
    docker =
      Budget.plan(inputs(%{available: 64 * @gb, docker: %{memory: div(3 * @gb, 2), cpus: 4}}),
        cost: @gb,
        reserve: 0
      )

    assert %{units: 3} = docker
    assert docker.reason =~ "docker-bound"

    assert %{cases: 5, units: 2} =
             Budget.plan(inputs(%{available: 64 * @gb, db_connections: 20}),
               cost: @gb,
               reserve: 0
             )

    assert %{units: 2, cases: 10} =
             Budget.plan(inputs(%{available: 64 * @gb}), cost: @gb, reserve: 0, want: 2)
  end

  @tag scenario: "testing/FR-901/S2"
  test "pins override the machine" do
    plan = Budget.plan(inputs(%{available: 0}), cost: @gb, reserve: 0, units: 3, total: 12)
    assert %{units: 3, cases: 4} = plan
    assert plan.reason == "lanes 3 (pinned), cases 4 each of 12, pinned"
  end

  test "no free memory still runs one lane" do
    assert %{units: 1, cases: 21} =
             Budget.plan(inputs(%{available: @gb}), cost: @gb, reserve: 2 * @gb)
  end

  test "this machine's inputs read" do
    assert %{cpus: cpus, available: available} = Budget.inputs()
    assert cpus == System.schedulers_online()
    assert is_integer(available) and available > 0
  end

  # testing/FR-901/S5, S6: real lane runners in their own BEAMs, on slot
  # ports moved by GATEHOUSE_HEAVY_PORT, so no slot of this machine is taken.
  # Each runs in its own git repository (its files under tmp/, which the lane
  # watch allows) and its own pool, so neither a whole-checkout `git status`
  # nor this machine's free memory paces its lanes.

  @runner """
  Application.ensure_all_started(:mix)

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
    def at_once, do: 3
  end

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: Table.at_once(), free: fn -> nil end),
    :gatehouse_lane_slots
  )

  [prefix, script, count] = System.argv()

  lanes =
    for index <- 1..String.to_integer(count),
        do: {"\#{prefix}\#{index}", "", {:script, script}, []}

  Gatehouse.Tests.Lanes.run(lanes, nil, root: File.cwd!(), table: Table, compile: false)
  IO.puts("in")
  """

  defp slot_env(dir, slots) do
    [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(slots + 2))},
      {"GATEHOUSE_MACHINE_SLOTS", Integer.to_string(slots)},
      {"XDG_STATE_HOME", Path.join(dir, "tmp")},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_TEST_PASSES", nil}
    ]
  end

  defp script(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, "#!/bin/sh\nmkdir -p tmp\ncd tmp\n" <> body)
    File.chmod!(path, 0o755)
    "./" <> name
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  defp runner(dir, env, args) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", @runner | args]},
        {:cd, dir},
        {:env, Enum.map(env, fn {k, v} -> {~c"#{k}", if(v, do: ~c"#{v}", else: false)} end)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    port
  end

  defp heard(port, text, timeout \\ 60_000) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(port, text, timeout)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{inspect(text)}")
    after
      timeout -> flunk("nothing said #{inspect(text)}")
    end
  end

  defp lines(path), do: path |> File.read!() |> String.split("\n", trim: true)

  defp until_lines(path, count, left \\ 300) do
    cond do
      File.exists?(path) and length(lines(path)) >= count ->
        lines(path)

      left == 0 ->
        flunk("#{path} never held #{count} lines")

      true ->
        receive do
        after
          100 -> until_lines(path, count, left - 1)
        end
    end
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag timeout: 180_000
  @tag scenario: "testing/FR-901/S5"
  test "two runners of 3 lanes on 4 slots run at most 4 lanes at once", %{tmp_dir: dir} do
    lane =
      script(dir, "lane.sh", """
      mkdir -p live
      touch live/$$
      ls live | wc -l | tr -d ' ' >> live-counts
      sleep 2
      rm live/$$
      echo ran >> ran
      """)

    env = slot_env(dir, 4)
    runners = for prefix <- ~w(a b), do: runner(dir, env, [prefix, lane, "3"])
    for port <- runners, do: assert(heard(port, ~r/^in$/) == "in")

    assert length(lines(Path.join([dir, "tmp", "ran"]))) == 6

    peak =
      dir
      |> Path.join("tmp/live-counts")
      |> lines()
      |> Enum.map(&String.to_integer/1)
      |> Enum.max()

    assert peak <= 4, "#{peak} lanes ran at once on 4 slots"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag timeout: 120_000
  @tag scenario: "testing/FR-901/S6"
  test "a lane killed with SIGKILL frees its slot for a waiting lane", %{tmp_dir: dir} do
    hold = script(dir, "hold.sh", "echo $$ >> held\nexec sleep 60\n")
    wait = script(dir, "wait.sh", "echo ran > waited\n")
    env = slot_env(dir, 2)

    runner(dir, env, ["hold", hold, "2"])
    [killed, other] = until_lines(Path.join([dir, "tmp", "held"]), 2)
    on_exit(fn -> System.cmd("kill", ["-9", other], stderr_to_stdout: true) end)

    waiter = runner(dir, env, ["wait", wait, "1"])
    heard(waiter, "waits, all 2 are held")
    refute File.exists?(Path.join([dir, "tmp", "waited"]))

    {_, 0} = System.cmd("kill", ["-9", killed])
    assert heard(waiter, ~r/^in$/, 5_000) == "in"
    assert File.read!(Path.join([dir, "tmp", "waited"])) == "ran\n"
  end
end
