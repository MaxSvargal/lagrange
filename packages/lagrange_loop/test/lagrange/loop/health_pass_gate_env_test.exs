defmodule Lagrange.Loop.HealthPassGateEnvTest do
  # protects: testing/FR-1615 the health pass alerts once a gate environment
  # class repeats three times in a UTC day, naming the rows.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass
  alias Lagrange.Loop.HealthPass.GateEnv

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @now ~U[2026-11-28 12:00:00Z]

  defp stream!(dir, rows) do
    path = Path.join(dir, "gate_env.jsonl")
    File.write!(path, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n")))
    path
  end

  defp row(class, time, slice),
    do: %{
      "class" => class,
      "step" => "test",
      "slice" => slice,
      "line" => "ERROR 40P01 (deadlock_detected) deadlock detected",
      "attempt" => 1,
      "time" => time
    }

  @tag scenario: "testing/FR-1615/S3"
  test "the third repeat in a day alerts", %{tmp_dir: dir} do
    three =
      for {time, slice} <- [
            {"2026-11-28T01:00:00Z", "gatehouse"},
            {"2026-11-28T05:00:00Z", "lagrange_loop"},
            {"2026-11-28T11:00:00Z", "ops"}
          ],
          do: row("pg_deadlock_40P01", time, slice)

    assert [f] = GateEnv.findings(stream!(dir, three), @now, HealthPass.limits())
    assert f.key == "gate_env:pg_deadlock_40P01:2026-11-28"
    for slice <- ~w(gatehouse lagrange_loop ops), do: assert(f.cause =~ slice)

    two = Enum.take(three, 2) ++ [row("oom_137", "2026-11-28T06:00:00Z", "ops")]
    assert GateEnv.findings(stream!(dir, two), @now, HealthPass.limits()) == []
  end

  test "rows of another day do not alert today", %{tmp_dir: dir} do
    yesterday = for h <- ~w(01 02 03), do: row("oom_137", "2026-11-27T#{h}:00:00Z", "ops")

    assert GateEnv.findings(stream!(dir, yesterday), @now, HealthPass.limits()) == []
    assert GateEnv.findings(nil, @now, HealthPass.limits()) == []
  end
end
