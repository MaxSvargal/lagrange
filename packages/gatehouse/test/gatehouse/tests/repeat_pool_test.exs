defmodule Gatehouse.Tests.RepeatPoolTest do
  # Sync: node_global -- it replaces the node's lane slot pool.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.{Lanes, Repeat}

  defmodule Pinned do
    def at_once, do: 2
    def cases, do: 8
  end

  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    counts = Path.join(root, "running")
    File.mkdir_p!(counts)
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    touch "#{counts}/$$"
    ls "#{counts}" | wc -l >> "#{root}/concurrent"
    echo "$@" >> "#{root}/args"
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
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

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
end
