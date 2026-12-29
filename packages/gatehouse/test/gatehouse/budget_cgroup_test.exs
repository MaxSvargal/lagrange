defmodule Gatehouse.BudgetCgroupTest do
  @moduledoc """
  Free memory is the lowest room up the run's own control group
  (`testing/FR-1242`, design D2), read over a fake `/proc` and
  `/sys/fs/cgroup` tree under a temporary root.
  """
  use ExUnit.Case, async: true
  # protects: a run inside a slice sizes its lanes by the slice's room, not the machine's

  alias Gatehouse.Budget
  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gb 1024 * 1024 * 1024
  @group "/user.slice/user-1000.slice/user@1000.service/prepush.slice/lagrange-prepush-1.service"

  # A systemd host on cgroup v2: the root group has no `memory.max`, the
  # slice holds the ceiling, the run's own service none.
  defp tree!(root, levels, available) do
    write!(root, "proc/self/cgroup", "0::#{@group}\n")

    write!(
      root,
      "proc/meminfo",
      "MemTotal: 33554432 kB\nMemAvailable: #{div(available, 1024)} kB\n"
    )

    write!(root, "sys/fs/cgroup/memory.current", "#{9 * @gb}\n")

    for {path, files} <- levels,
        {file, value} <- files,
        do: write!(root, Path.join(["sys/fs/cgroup", path, file]), value <> "\n")

    root
  end

  defp write!(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp slice, do: Path.dirname(@group)

  @tag scenario: "testing/FR-1242/S3"
  test "the slice's ceiling binds before the machine's memory", %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(),
           [
             {"memory.high", "#{14 * @gb}"},
             {"memory.max", "#{18 * @gb}"},
             {"memory.current", "#{12 * @gb}"}
           ]},
          {@group, [{"memory.high", "max"}, {"memory.max", "max"}, {"memory.current", "#{@gb}"}]}
        ],
        20 * @gb
      )

    assert Budget.available(root) == 2 * @gb

    pool = Lanes.slot_pool(units: 10, free: fn -> Budget.available(root) end, reserve: 0)
    lanes = for _ <- 1..10, do: spawn(fn -> receive do: (:never -> :ok) end)
    me = self()

    waiters =
      for lane <- lanes do
        spawn(fn ->
          send(pool, {:take, self(), 2 * @gb})
          receive do: (:slot -> send(me, {:admitted, lane}))
          receive do: (:never -> :ok)
        end)
      end

    assert_receive {:admitted, _}
    refute_receive {:admitted, _}, 300
    Enum.each(waiters ++ lanes, &Process.exit(&1, :kill))
  end

  # prepush.slice of the check host on 2026-12-29: 62.7 GB of RAM, a 15 GB `memory.high`.
  defp host!(dir, available) do
    root =
      tree!(
        dir,
        [{slice(), [{"memory.high", "#{15 * @gb}"}, {"memory.current", "#{4 * @gb}"}]}],
        available
      )

    write!(
      root,
      "proc/meminfo",
      "MemTotal: #{63 * 1024 * 1024} kB\nMemAvailable: #{div(available, 1024)} kB\n"
    )

    root
  end

  describe "the reserve is a share of what binds" do
    @describetag scenario: "testing/FR-901/S1"

    setup do
      Gatehouse.Config.put_scoped(:env, %{})
      :ok
    end

    test "a slice keeps a tenth of its own limit, at least 2 GB", %{tmp_dir: dir} do
      assert %{available: available, reserve: reserve} = Budget.memory(host!(dir, 40 * @gb))
      assert {available, reserve} == {11 * @gb, 2 * @gb}

      inputs = %{cpus: 64, idle: nil, total: 63 * @gb, available: available, reserve: reserve}
      inputs = Map.merge(inputs, %{disk: nil, docker: nil, db_connections: nil})
      assert %{units: 4} = Budget.plan(inputs, cost: 2 * @gb)
    end

    test "a machine short of memory keeps its own tenth", %{tmp_dir: dir} do
      assert %{available: available, reserve: reserve} = Budget.memory(host!(dir, 12 * @gb))
      assert available == 12 * @gb
      assert reserve == div(63 * @gb, 10)
    end
  end

  test "a level with no numeric limit is passed over and the machine's memory binds",
       %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(), [{"memory.high", "max"}, {"memory.current", "#{12 * @gb}"}]},
          {@group, [{"memory.max", "max"}, {"memory.current", "#{@gb}"}]}
        ],
        20 * @gb
      )

    assert Budget.available(root) == 20 * @gb
  end

  test "the lower of memory.high and memory.max at one level binds", %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(),
           [
             {"memory.high", "#{16 * @gb}"},
             {"memory.max", "#{15 * @gb}"},
             {"memory.current", "#{12 * @gb}"}
           ]}
        ],
        20 * @gb
      )

    assert Budget.available(root) == 3 * @gb
  end

  # guards: reclaimable page cache is not use, or a slice full of cache plans one lane
  test "a group's inactive file cache counts as free room", %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(),
           [
             {"memory.high", "#{15 * @gb}"},
             {"memory.current", "#{10 * @gb}"},
             {"memory.stat", "anon #{@gb}\ninactive_file #{7 * @gb}\nactive_file #{@gb}"}
           ]}
        ],
        20 * @gb
      )

    # 15 - (10 - 7) = 12 GB, not 15 - 10 = 5 GB
    assert Budget.available(root) == 12 * @gb
  end

  test "an inactive file larger than memory.current clamps the use at zero", %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(),
           [
             {"memory.high", "#{15 * @gb}"},
             {"memory.current", "#{@gb}"},
             {"memory.stat", "inactive_file #{3 * @gb}"}
           ]}
        ],
        20 * @gb
      )

    assert Budget.available(root) == 15 * @gb
  end

  test "without memory.stat or its inactive_file line memory.current counts whole",
       %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [
          {slice(), [{"memory.high", "#{15 * @gb}"}, {"memory.current", "#{10 * @gb}"}]},
          {@group,
           [
             {"memory.max", "#{15 * @gb}"},
             {"memory.current", "#{10 * @gb}"},
             {"memory.stat", "anon #{@gb}"}
           ]}
        ],
        20 * @gb
      )

    assert Budget.available(root) == 5 * @gb
  end

  test "a group past its ceiling has no room, never a negative one", %{tmp_dir: dir} do
    root =
      tree!(
        dir,
        [{slice(), [{"memory.high", "#{14 * @gb}"}, {"memory.current", "#{15 * @gb}"}]}],
        20 * @gb
      )

    assert Budget.available(root) == 0
  end
end
