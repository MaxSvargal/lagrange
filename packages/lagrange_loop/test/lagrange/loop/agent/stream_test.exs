defmodule Lagrange.Loop.Agent.StreamTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-022, a turn's usage is read once per message
  # id, over the transcript fixture the session ingest of coding-loop/FR-168
  # reads, so the loop and the ingest count the same tokens

  alias Lagrange.Loop.Agent.Stream

  @fixture Path.expand(
             "../../../../../gatehouse_openspec/test/fixtures/sessions/subagent.jsonl",
             __DIR__
           )

  @tag subject: "coding-loop/FR-168/S1"
  test "a message on three lines is one call" do
    events =
      @fixture
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    assert [%{id: "m1", input: 100, output: 50, tools: ["Bash"]}, %{id: "m2", input: 10}] =
             Stream.calls(events)

    assert %{calls: 2, input: 110, output: 55, tool_calls: 1} = Stream.figures(events)
  end
end
