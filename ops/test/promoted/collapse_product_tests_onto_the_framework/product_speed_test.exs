# Promoted from openspec/changes/collapse-product-tests-onto-the-framework/contract/product_speed_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Axonn.Promoted.CollapseProductTestsOntoTheFramework.ProductSpeedTest do
  @moduledoc """
  `testing/FR-014/S1`, `FR-014/S3`, `FR-015/S2` -- the timing report, the
  wall-clock budget and the repeat step, read by `Ops.ProductTests`.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @apps ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"]

  defp row(file, ms, slow \\ nil), do: %{file: file, ms: ms, slow: slow}

  @tag subject: "Ops.ProductTests/product-speed-a-file-over-two-seconds-without-a"
  test "a file over two seconds without a slow reason is reported with its time" do
    rows = [
      row("test/quick_test.exs", 40),
      row("test/heavy_test.exs", 3_000),
      row("test/reasoned_test.exs", 5_000, "compiles a generated app")
    ]

    assert [%{file: "test/heavy_test.exs", report: true, detail: detail}] =
             Gatehouse.Tests.Speed.speed(rows, budget_s: 1_000, wall_s: 10)

    assert detail =~ "3.0 s"
  end

  @tag subject: "Ops.ProductTests/product-speed-a-run-over-budget-by-more-than"
  test "a run over budget by more than a fifth names its five slowest files" do
    rows = for n <- 1..8, do: row("test/f#{n}_test.exs", n * 100)

    assert [%{file: nil, detail: detail}] =
             Gatehouse.Tests.Speed.speed(rows, budget_s: 100, wall_s: 130)

    for n <- 4..8, do: assert(detail =~ "test/f#{n}_test.exs")
    refute detail =~ "test/f3_test.exs"
    assert [] = Gatehouse.Tests.Speed.speed(rows, budget_s: 100, wall_s: 119)

    for app <- @apps do
      assert {:ok, budget} = Gatehouse.Tests.Speed.budget(Path.join(@root, app)), app
      assert is_integer(budget) and budget > 0
    end
  end

  @tag subject: "Ops.ProductTests/product-speed-prepush-runs-the-repeat-check-over-the"
  test "prepush runs the repeat check over the selected product tests" do
    assert Enum.any?(Ops.Gates.list(:prepush), &(&1.name == "product_repeat"))
    refute Enum.any?(Ops.Gates.list(:precommit), &(&1.name == "product_repeat"))
  end
end
