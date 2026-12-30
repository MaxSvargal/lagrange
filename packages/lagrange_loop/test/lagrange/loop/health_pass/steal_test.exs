defmodule Lagrange.Loop.HealthPass.StealTest do
  # protects: coding-loop/FR-12422 over 15% of the CPU time stolen for an hour is one
  # alert that says it is the provider's and names the hours; less, or a shorter time,
  # is none
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.HealthPass.Steal

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @at ~U[2026-12-29 17:50:00Z]

  setup %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:proc, dir)
  end

  # Each ten minutes of `percents` gives 1000 ticks, that percent of them stolen.
  defp passes(dir, percents) do
    percents
    |> Enum.with_index()
    |> Enum.reduce({0, []}, fn {percent, i}, {stolen, _} ->
      stolen = stolen + percent * 10
      total = (i + 1) * 1000
      File.write!(Path.join(dir, "stat"), "cpu  #{total - stolen} 0 0 0 0 0 0 #{stolen} 0 0\n")
      now = DateTime.add(@at, (i - length(percents) + 1) * 600)
      {stolen, Steal.findings(dir, now, HealthPass.limits())}
    end)
    |> elem(1)
  end

  @tag scenario: "coding-loop/FR-12422/S1"
  test "an hour over the bound is one alert that names the provider and the hours", %{
    tmp_dir: dir
  } do
    assert [%{key: "steal:" <> _, cause: cause}] =
             passes(dir, List.duplicate(10, 6) ++ List.duplicate(23, 7))

    assert cause =~ "the provider took 23.0% of the CPU time"
    assert cause =~ "over the last 60 min, over the bound of 15%"
    assert cause =~ "the provider's load, not ours"
    assert cause =~ "2026-12-29 17:00 23.0%"
    refute cause =~ "2026-12-29 15:00"
  end

  @tag scenario: "coding-loop/FR-12422/S2"
  test "a mean under the bound, or under an hour of readings, is none", %{tmp_dir: dir} do
    assert passes(dir, List.duplicate(23, 6)) == []
    File.rm!(Path.join(dir, "steal-samples.tsv"))
    assert passes(dir, List.duplicate(12, 12) ++ [23]) == []
    assert Steal.findings(nil, @at, HealthPass.limits()) == []
  end
end
