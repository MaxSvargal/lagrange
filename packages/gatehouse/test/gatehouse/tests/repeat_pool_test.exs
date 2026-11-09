defmodule Gatehouse.Tests.RepeatPoolTest do
  # Sync: node_global -- it replaces the node's lane slot pool and sets the gate's base.
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.Tests.{Lanes, Repeat}

  defmodule Pinned do
    def at_once, do: 2
    def cases, do: 8
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    counts = Path.join(root, "running")
    File.mkdir_p!(counts)
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    touch "#{counts}/$$"
    ls "#{counts}" | wc -l >> "#{root}/concurrent"
    echo "$(pwd) $@" >> "#{root}/args"
    sleep 0.2
    rm "#{counts}/$$"
    echo "1 test, 0 failures"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    for n <- 1..6, do: File.mkdir_p!(Path.join(root, "packages/p#{n}"))

    if old = Process.whereis(:gatehouse_lane_slots) do
      ref = Process.monitor(old)
      Process.exit(old, :kill)
      assert_receive {:DOWN, ^ref, :process, _, _}
    end

    Process.register(Lanes.slot_pool(units: 2, free: fn -> nil end), :gatehouse_lane_slots)

    on_exit(fn ->
      if pool = Process.whereis(:gatehouse_lane_slots), do: Process.exit(pool, :kill)
    end)

    %{root: root, mix: Path.join(bin, "mix")}
  end

  @tag scenario: "testing/FR-903/S1"
  test "package repeats run their compiles and seeds under the lanes' slots", %{
    root: root,
    mix: mix
  } do
    dirs = for n <- 1..6, do: "packages/p#{n}"

    Repeat.packages(root, dirs, 3,
      base: "no-such-ref-#{System.unique_integer()}",
      table: Pinned,
      mix: mix
    )

    peaks =
      root
      |> Path.join("concurrent")
      |> File.read!()
      |> String.split()
      |> Enum.map(&String.to_integer/1)

    assert length(peaks) == 6 * 4
    assert Enum.max(peaks) <= 2

    seeds =
      root
      |> Path.join("args")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.filter(&(&1 =~ "--seed"))

    assert length(seeds) == 18
    assert Enum.all?(seeds, &(&1 =~ "--max-cases 4"))
  end

  @tag subject: "Gatehouse.Tests.Repeat.packages/4"
  test "a lane far ahead of origin/main repeats only what it changed since it left the base",
       %{root: root, mix: mix} do
    for n <- 1..6, do: put!(root, "packages/p#{n}/lib/p.ex", "v1")
    repo!(root, %{})
    git!(root, ["update-ref", "refs/remotes/origin/main", "HEAD"])
    put!(root, "packages/p1/lib/p.ex", "v2")
    commit!(root, "main moves past origin/main")
    git!(root, ["branch", "lane"])
    put!(root, "packages/p2/lib/p.ex", "v2")
    commit!(root, "main moves on after the lane left it")
    git!(root, ["checkout", "-q", "lane"])
    put!(root, "packages/p3/lib/p.ex", "v2")
    commit!(root, "the lane's work")
    put!(root, "packages/p4/lib/p.ex", "v2")

    dirs = for n <- 1..6, do: "packages/p#{n}"

    Gatehouse.Base.with_ref("main", fn ->
      Repeat.packages(root, dirs, 1, table: Pinned, mix: mix)
    end)

    ran =
      root
      |> Path.join("args")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&(&1 |> String.split() |> hd() |> Path.basename()))
      |> Enum.uniq()
      |> Enum.sort()

    assert ran == ["p3", "p4"]
  end

  @tag subject: "Gatehouse.Tests.Lanes.with_slot/4"
  test "a slot that is never freed fails the step within its deadline, naming the package",
       %{root: root, mix: mix} do
    pool = Process.whereis(:gatehouse_lane_slots)
    holders = for _ <- 1..2, do: spawn(fn -> receive do: (:never -> :ok) end)
    for holder <- holders, do: send(pool, {:take, holder, 1})
    on_exit(fn -> Enum.each(holders, &Process.exit(&1, :kill)) end)

    error =
      assert_raise Mix.Error, fn ->
        Repeat.packages(root, ["packages/p1"], 2,
          base: "no-such-ref-#{System.unique_integer()}",
          table: Pinned,
          mix: mix,
          deadline: 1_000
        )
      end

    assert error.message =~ "packages/p1: waited 1 s for a compile slot"
    refute File.exists?(Path.join(root, "args"))
  end

  @tag subject: "Gatehouse.Tests.SuiteChecks.seeded_runs/3"
  test "a seeded run past its deadline is stopped, named with its seed, and leaves no process",
       %{root: root} do
    hung = Path.join(root, "hung")
    hang = Path.join(root, "bin/hang")

    File.write!(hang, """
    #!/bin/sh
    [ "$1" = compile ] && exit 0
    echo $$ >> "#{hung}"
    sleep 120 &
    echo $! >> "#{hung}"
    wait
    """)

    File.chmod!(hang, 0o755)

    error =
      assert_raise Mix.Error, fn ->
        Repeat.packages(root, ["packages/p1"], 1,
          base: "no-such-ref-#{System.unique_integer()}",
          table: Pinned,
          mix: hang,
          deadline: 3_000
        )
      end

    assert error.message =~
             ~r/packages\/p1: seed \d+ ran no tests after [\d.]+ min: stopped at its 3 s deadline/

    pids = with {:ok, text} <- File.read(hung), do: String.split(text), else: (_ -> [])

    for pid <- pids,
        do: assert({_, 1} = System.cmd("kill", ["-0", pid], stderr_to_stdout: true))
  end
end
