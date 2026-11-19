defmodule Gatehouse.StepRowsTest do
  @moduledoc """
  `testing/FR-1386`: every step of a gate run is one `gate_step` event, and
  a step that ran holds `queued_ms`, the wait from its ready time to its start.
  """
  # protects: testing/FR-1386, one gate_step event per step with its queue time
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a"})
    %{root: dir}
  end

  @tag subject: "testing/FR-1386/S1"
  test "a cached step is counted per step", %{root: root} do
    passed = fn step -> if step.name == "format", do: {:key, String.duplicate("k", 64), nil} end
    results = Gates.run([step("format"), step("credo"), step("compile")], passed: passed)
    Catches.record(root, "precommit", results, env: %{})

    by_step = Map.new(steps(root), &{&1["step"], &1})
    assert map_size(by_step) == 3
    assert %{"status" => "cached", "seconds" => +0.0} = by_step["format"]
    refute Map.has_key?(by_step["format"], "queued_ms")
    assert %{"status" => "ok", "queued_ms" => _} = by_step["credo"]
  end

  @tag subject: "testing/FR-1386/S2"
  test "a step that waits for a slot records the wait", %{root: root} do
    work = runs_for(600)
    results = Gates.run([step("a", work), step("b", work)], max_parallel: 1)
    Catches.record(root, "precommit", results, env: %{})

    [first, second] = steps(root) |> Enum.map(& &1["queued_ms"]) |> Enum.sort()
    assert first < 200
    assert second >= 550
  end

  @tag subject: "testing/FR-1386/S2"
  test "a step behind a dependency waits from the dependency's end", %{root: root} do
    behind = %{step("b") | needs: ["a"]}
    Catches.record(root, "precommit", Gates.run([step("a", runs_for(600)), behind]), env: %{})

    assert %{"b" => queued} = Map.new(steps(root), &{&1["step"], &1["queued_ms"]})
    assert queued < 200
  end

  defp runs_for(ms) do
    fn _ ->
      receive do
      after
        ms -> :ok
      end
    end
  end

  defp step(name, run \\ fn _ -> :ok end),
    do: %Step{name: name, run: run, fix: {:edit, "x"}, after: []}

  defp steps(root) do
    root
    |> Gatehouse.Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == "gate_step"))
    |> Enum.map(& &1["data"])
  end
end
