defmodule Lagrange.Engine.Roles.Model.ReplySummaryTest do
  @moduledoc """
  A schema reply's summary, decoded out of its `StructuredOutput` input as it
  streams (`agents/FR-281`, `studio/FR-016/S4`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.Model.ReplySummary

  defp drawn(events) do
    {_state, pieces} =
      Enum.reduce(events, {ReplySummary.new(), []}, fn event, {state, pieces} ->
        {state, said} = ReplySummary.feed(state, event)
        {state, if(said == "", do: pieces, else: [said | pieces])}
      end)

    Enum.reverse(pieces)
  end

  defp block(index, fragments) do
    start = %{
      "type" => "content_block_start",
      "index" => index,
      "content_block" => %{"type" => "tool_use", "name" => "StructuredOutput", "input" => %{}}
    }

    deltas =
      for json <- fragments,
          do: %{
            "type" => "content_block_delta",
            "index" => index,
            "delta" => %{"type" => "input_json_delta", "partial_json" => json}
          }

    for event <- [start | deltas] ++ [%{"type" => "content_block_stop", "index" => index}],
        do: %{"type" => "stream_event", "event" => event}
  end

  @tag subject: "Lagrange.Engine.Roles.Model.ReplySummary/fragment-cut-inside-escape-drawn"
  test "a fragment cut inside an escape is drawn once the escape is whole" do
    pieces = drawn(block(0, [~s({"summary": "caf\\u00), ~s(e9 \\"ok), ~s(\\" \\\\ done"})]))

    assert pieces == ["caf", "é \"ok", "\" \\ done"]
  end

  @tag subject: "Lagrange.Engine.Roles.Model.ReplySummary/summary-nested-below-top-level"
  test "a summary nested below the top level, or a key's name in a value, is not drawn" do
    fragments = [
      ~s({"plan": {"summary": "nested"}, "note": "\\"summary\\": no", ),
      ~s("summary": "top"})
    ]

    assert drawn(block(0, fragments)) == ["top"]
  end

  @tag subject: "Lagrange.Engine.Roles.Model.ReplySummary/second-call-draws-only-what"
  test "a second call draws only what extends the sentence already drawn" do
    first = block(1, [~s({"verified": false, "summary": "It renders), ~s( three beans."})])
    second = block(0, [~s({"summary": "It renders three beans."}), ~s(, "failures": []})])
    longer = block(0, [~s({"summary": "It renders three beans. And their roasts."})])
    reworded = block(0, [~s({"summary": "Three beans are rendered."})])

    assert drawn(first ++ second) == ["It renders", " three beans."]
    assert drawn(first ++ longer) == ["It renders", " three beans.", " And their roasts."]
    assert drawn(first ++ reworded) == ["It renders", " three beans."]
  end

  @tag subject: "Lagrange.Engine.Roles.Model.ReplySummary/another-tool-s-input-text"
  test "another tool's input and text deltas draw nothing" do
    [start | rest] = block(0, [~s({"summary": "not this"})])
    other = [put_in(start, ["event", "content_block", "name"], "Write") | rest]

    text = %{
      "type" => "stream_event",
      "event" => %{
        "type" => "content_block_delta",
        "index" => 0,
        "delta" => %{"type" => "text_delta", "text" => ~s({"summary": "nor this"})}
      }
    }

    assert drawn([text | other]) == []
  end
end
