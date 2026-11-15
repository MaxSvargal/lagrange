defmodule Lagrange.Loop.Agent.StreamTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-022, a turn's usage is read once per message
  # id, over the transcript fixture the session ingest of coding-loop/FR-168
  # reads, so the loop and the ingest count the same tokens
  # protects: coding-loop/FR-376, a message id reused across calls of a turn
  # counts each of those calls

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

  @tag scenario: "coding-loop/FR-376/S3"
  test "a message id the CLI reuses across two calls is two calls" do
    events =
      Path.expand("../../../fixtures/loop/streams/reused_message_id.jsonl", __DIR__)
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)

    assert [
             %{id: "msg_011Ch2u8", context: 23_929, tools: ["Read", "Read"]},
             %{id: "msg_011Ch2u8", context: 24_163, tools: []}
           ] = Stream.calls(events)

    assert %{calls: 2, cache_creation: 12_779, cache_read: 35_309, peak: 24_163, tool_calls: 2} =
             Stream.figures(events)

    keys = for event <- events, call = Stream.call(event), uniq: true, do: elem(call, 0)
    assert length(keys) == 2
  end
end
