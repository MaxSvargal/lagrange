defmodule Ops.TierScenarioItemsTest do
  @moduledoc """
  A tier lane splits by the Molecule scenarios its files name, and its items
  run side by side while their declared memory fits the room under the
  run's slice and their scenarios the Docker turns (`testing/FR-1246`,
  design D6 and D7). The pool is driven with injected turn and free-memory
  readers, the room read over a fake cgroup tree.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1246: independent container scenarios of a tier run together,
  # bounded by the slice's room and the Docker turns

  alias Gatehouse.Budget
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gb 1024 * 1024 * 1024
  @dir "packages/lagrange_host"
  @group "/user.slice/user-1000.slice/user@1000.service/prepush.slice/lagrange-prepush-1.service"

  defp put(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  # A Molecule test file under the host package that runs `scenario` by name.
  defp molecule!(root, file, scenario) do
    call =
      case scenario do
        nil -> ~s|LagrangeHost.Molecule.run(%{}, "/", System.get_env("SCENARIO"))|
        name -> ~s|LagrangeHost.Molecule.run(%{}, "/", "#{name}")|
      end

    put(root, Path.join([@dir, "test", file]), """
    defmodule #{Macro.camelize(Path.basename(file, ".exs"))} do
      use ExUnit.Case, async: true
      @moduletag :integration_docker
      test "converges", do: assert(#{call})
    end
    """)

    "test/" <> file
  end

  defp lane(files),
    do:
      {"tier-integration_docker-host", @dir, ["--only", "integration_docker" | files],
       [{"GATEHOUSE_TEST_PASSES", "run.etf"}]}

  defp files({_name, _dir, ["--only", _tag | files], _env}), do: files

  # A systemd host whose prepush slice holds `high` with `used` in use.
  defp slice!(root, high, used) do
    put(root, "proc/self/cgroup", "0::#{@group}\n")
    put(root, "proc/meminfo", "MemTotal: 67108864 kB\nMemAvailable: #{div(60 * @gb, 1024)} kB\n")
    slice = Path.join("sys/fs/cgroup", Path.dirname(@group))
    put(root, Path.join(slice, "memory.high"), "#{high}\n")
    put(root, Path.join(slice, "memory.current"), "#{used}\n")
    root
  end

  # Five due files naming five scenarios, each an item, each asking the pool
  # at a lane of 1 GiB and a declared 2 GiB a scenario.
  defp five_items(root) do
    files = for n <- 1..5, do: molecule!(root, "s#{n}_molecule_test.exs", "scen#{n}")
    items = Ops.Lanes.scenario_items(lane(files), root)
    assert length(items) == 5
    items
  end

  defp pool(root, turns) do
    Lanes.slot_pool(
      cap: 16,
      idle: nil,
      free: fn -> Budget.available(root) end,
      reserve: 0,
      turns: fn -> turns end,
      settle: 60_000,
      recheck: 50
    )
  end

  # A lane process per item that asks `pool` at the item's cost and tells the
  # test once it holds a slot; it returns once the item has asked.
  defp ask(pool, {name, _dir, _args, env}) do
    me = self()
    {cost, scenarios} = Lanes.scenario_cost(env, @gb, 2 * @gb)

    pid =
      spawn_link(fn ->
        send(pool, {:take, self(), cost, :sized, scenarios, nil})
        send(me, {:asked, self()})
        receive do: ({:slot, _cases} -> send(me, {:started, name, self()}))
        receive do: (:never -> :ok)
      end)

    receive do: ({:asked, ^pid} -> pid)
  end

  defp started(timeout) do
    receive do
      {:started, name, pid} -> [{name, pid} | started(timeout)]
    after
      timeout -> []
    end
  end

  defp status(pool) do
    ref = make_ref()
    send(pool, {:status, self(), ref})
    receive do: ({^ref, status} -> status)
  end

  @tag scenario: "testing/FR-1246/S1"
  test "independent scenarios run together, held by the Docker turns", %{tmp_dir: tmp} do
    root = slice!(tmp, 14 * @gb, 2 * @gb)
    pool = pool(root, 3)

    for item <- five_items(root), do: ask(pool, item)

    running = started(300)
    assert length(running) == 3

    [{_name, first} | _] = running
    send(pool, {:give, first})
    assert [_fourth] = started(300)

    line = Lanes.most_at_once(status(pool))
    assert line =~ "most items at once 3"
    assert line =~ "held there by the Docker turns"
  end

  @tag scenario: "testing/FR-1246/S2"
  test "files sharing a scenario stay in one item", %{tmp_dir: root} do
    a = molecule!(root, "a_molecule_test.exs", "loop_host")
    b = molecule!(root, "b_molecule_test.exs", "loop_host")
    c = molecule!(root, "c_molecule_test.exs", "cohost")

    items = Ops.Lanes.scenario_items(lane([a, b, c]), root)
    assert length(items) == 2

    assert Enum.map(items, &files/1) |> Enum.sort() == [[a, b], [c]] |> Enum.sort()

    for {_name, @dir, _args, env} <- items do
      assert {"GATEHOUSE_TEST_PASSES", "run.etf"} in env
      assert {_, scenarios} = List.keyfind(env, "GATEHOUSE_TIER_SCENARIOS", 0)
      assert scenarios in ["loop_host", "cohost"]
    end
  end

  @tag scenario: "testing/FR-1246/S2"
  test "a lane of one scenario stays whole, a file naming none runs apart", %{tmp_dir: root} do
    a = molecule!(root, "a_molecule_test.exs", "loop_host")
    b = molecule!(root, "b_molecule_test.exs", "loop_host")

    assert [{"tier-integration_docker-host", @dir, _, _}] =
             Ops.Lanes.scenario_items(lane([a, b]), root)

    env_named = molecule!(root, "e_molecule_test.exs", nil)
    items = Ops.Lanes.scenario_items(lane([a, env_named]), root)
    assert Enum.map(items, &files/1) |> Enum.sort() == [[a], [env_named]]
  end

  @tag scenario: "testing/FR-1246/S3"
  test "the slice's ceiling binds", %{tmp_dir: tmp} do
    root = slice!(tmp, 14 * @gb, 8 * @gb)
    pool = pool(root, 8)

    for item <- five_items(root), do: ask(pool, item)

    assert length(started(300)) == 2
    line = Lanes.most_at_once(status(pool))
    assert line =~ "most items at once 2"
    assert line =~ "held there by memory"
  end

  test "the container engine's CPU under the run's user manager is read from its user slice",
       %{tmp_dir: root} do
    put(root, "proc/self/cgroup", "0::#{@group}\n")

    put(
      root,
      "sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/user.slice/cpu.stat",
      "usage_usec 7000000\nuser_usec 5000000\n"
    )

    assert Budget.container_cpu(root) == 7_000_000
    assert Budget.container_cpu(Path.join(root, "nowhere")) == nil
  end
end
