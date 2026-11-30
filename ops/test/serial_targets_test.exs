defmodule Ops.SerialTargetsTest do
  @moduledoc """
  `testing/FR-1336`: the serial module counts of gatehouse, lagrange_kernel
  and lagrange_gen are at their targets, the `sync` rows of gatehouse and
  lagrange_gen equal their counts, and a module turned back to serial is
  reported.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1336
  # guards: a package whose serial count climbs back over its target, or a sync row left above its count

  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../..", __DIR__)
  @targets %{"gatehouse" => 24, "lagrange_kernel" => 58, "lagrange_gen" => 4}
  @rows_equal ~w(gatehouse lagrange_gen)

  defp package(name), do: Path.join(@root, "packages/#{name}")

  defp sync_row(dir) do
    dir
    |> Path.join("test.ceiling")
    |> File.read!()
    |> String.split("\n")
    |> Enum.find_value(fn line ->
      case Regex.run(~r/^sync\s+(\d+)/, line) do
        [_, count] -> String.to_integer(count)
        nil -> nil
      end
    end)
  end

  @tag scenario: "testing/FR-1336/S1"
  test "testing/FR-1336/S1 the counts meet their targets" do
    for {name, target} <- @targets do
      count = SuiteChecks.sync_count(package(name))
      assert count <= target, "#{name}: #{count} serial modules, the target is #{target}"
    end

    for name <- @rows_equal do
      dir = package(name)
      count = SuiteChecks.sync_count(dir)
      assert sync_row(dir) == count, "#{name}: sync row #{inspect(sync_row(dir))}, count #{count}"
    end
  end

  @tag scenario: "testing/FR-1336/S2"
  test "testing/FR-1336/S2 a module turned back to serial is reported", %{tmp_dir: tmp} do
    # One async module and a ceiling at its count: copying the whole test
    # tree and scanning it twice outran the 60 s timeout on a loaded seat.
    copy = Path.join(tmp, "gatehouse")
    module = Path.join(copy, "test/gatehouse/heavy_run_disk_test.exs")
    File.mkdir_p!(Path.dirname(module))
    File.cp!(Path.join(package("gatehouse"), "test/gatehouse/heavy_run_disk_test.exs"), module)
    File.write!(Path.join(copy, "test.ceiling"), "sync #{SuiteChecks.sync_count(copy)}\n")

    assert SuiteChecks.over(copy, %{"sync" => SuiteChecks.sync_count(copy)}) == []

    File.write!(
      module,
      String.replace(
        File.read!(module),
        "  use ExUnit.Case, async: true",
        "  # Sync: node_global -- turned back to serial.\n  use ExUnit.Case, async: false",
        global: false
      )
    )

    row = sync_row(copy)

    assert [%{report: true, detail: detail}] =
             SuiteChecks.over(copy, %{"sync" => SuiteChecks.sync_count(copy)})

    assert detail == "gatehouse: sync #{row + 1} > #{row} in gatehouse/test.ceiling"
  end
end
