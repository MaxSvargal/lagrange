# protects: observability/FR-040 the loop runner keeps one subagent record per running subagent
defmodule Lagrange.Loop.RunnerAgentRunsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Runner

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @stream Path.expand("../../fixtures/loop/streams/two_subagents.jsonl", __DIR__)

  defp events do
    @stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
  end

  defp records(dir) do
    for file <- Path.wildcard(Path.join(dir, "*.json")),
        into: %{},
        do: {Path.basename(file, ".json"), file |> File.read!() |> JSON.decode!()}
  end

  @tag scenario: "observability/FR-040/S1"
  test "two subagents of one loop turn are two runs", %{
    tmp_dir: dir
  } do
    [init, first, second | rest] = events()
    Enum.each([init, first, second], &Runner.subagent_run(dir, &1))

    assert %{"toolu_a1" => a1, "toolu_a2" => a2} = records(dir)
    assert %{"session" => "s1", "kind" => "Explore", "since" => since} = a1
    assert {:ok, _at, 0} = DateTime.from_iso8601(since)
    assert a2["kind"] == "general-purpose"

    Enum.each(rest, &Runner.subagent_run(dir, &1))

    assert Map.keys(records(dir)) == ["toolu_a2"]
  end
end
