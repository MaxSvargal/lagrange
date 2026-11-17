defmodule Lagrange.Engine.Roles.Model.ToolCallsTest do
  @moduledoc """
  `Lagrange.ModelAccess.Cli.Events` over the tool shapes a harness writes: one
  fact per call, announced before its arguments, and none from any other event.
  """
  use ExUnit.Case, async: true

  describe "the parser, over the shapes the harness actually writes" do
    @tag subject: "Lagrange.Engine.Roles.Model.ToolCalls/tool-result-keeps-result-key"
    test "a tool result keeps a `result` key even when the tool returned nothing" do
      {:ok, event} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"user","message":{"role":"user","content":[) <>
            ~s({"tool_use_id":"a","type":"tool_result"}]}})
        )

      assert [fact] = Lagrange.ModelAccess.Cli.Events.tool_events(event)
      assert fact.status == "ok"

      payload = Lagrange.Engine.Roles.Model.ToolCalls.payload(fact, "Read")
      assert Map.has_key?(payload, "result")
      assert payload["result"] == nil
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/assistant-turn-opening-several-calls"
    test "an assistant turn opening several calls answers with one fact each" do
      {:ok, event} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"assistant","message":{"role":"assistant","content":[) <>
            ~s({"type":"tool_use","id":"a","name":"Read","input":{"p":1}},) <>
            ~s({"type":"text","text":"and then"},) <>
            ~s({"type":"tool_use","id":"b","name":"Grep","input":{}}]}})
        )

      assert [first, second] = Lagrange.ModelAccess.Cli.Events.tool_events(event)

      assert first == %{tool_use_id: "a", name: "Read", status: "invoked", input: %{"p" => 1}}
      assert second == %{tool_use_id: "b", name: "Grep", status: "invoked", input: %{}}
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/call-announced-before-message-carries"
    test "a call is announced before the message that carries its arguments" do
      # `agents`: a tool must be visible WHILE it runs. The announcement lands
      # on the streaming envelope; the `assistant` message that carries the
      # arguments follows it, under the same id.
      {:ok, announced} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"stream_event","parent_tool_use_id":null,) <>
            ~s("event":{"type":"content_block_start","index":1,) <>
            ~s("content_block":{"type":"tool_use","id":"a","name":"Read","input":{}}}})
        )

      {:ok, completed} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"assistant","message":{"role":"assistant","content":[) <>
            ~s({"type":"tool_use","id":"a","name":"Read","input":{"p":1}}]}})
        )

      assert [opening] = Lagrange.ModelAccess.Cli.Events.tool_events(announced)
      assert [whole] = Lagrange.ModelAccess.Cli.Events.tool_events(completed)

      # One call, one identity, one status -- not a new state before it.
      assert opening.tool_use_id == whole.tool_use_id
      assert opening.name == whole.name
      assert opening.status == "invoked"

      # ⚠️ ABSENT, not `nil`. The harness sends `input: {}` here and the real
      # arguments moments later; a caller merging the two must not have the
      # announcement blank what the completion carries.
      refute Map.has_key?(opening, :input)
      assert whole.input == %{"p" => 1}
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/argument-fragment-not-tool-fact"
    test "🔒 an argument fragment is not a tool fact" do
      # `agents`: storing the fragments as well gives one input two places to
      # disagree. The complete arguments arrive on the message above.
      {:ok, event} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"stream_event","event":{"type":"content_block_delta","index":1,) <>
            ~s("delta":{"type":"input_json_delta","partial_json":"{\\"p\\":"}}})
        )

      assert Lagrange.ModelAccess.Cli.Events.tool_events(event) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/every-other-event-harness-writes"
    test "every other event the harness writes carries no tool facts" do
      for line <- [init_line(), result_line(), ~s({"type":"stream_event","event":{}})] do
        {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

        assert Lagrange.ModelAccess.Cli.Events.tool_events(event) == [],
               "#{line} produced a tool fact"
      end
    end
  end

  describe "a sub-agent's call" do
    @tag scenario: "engine/FR-545/S3"
    test "names the call that spawned it, in its facts and rows; a top-level call does not" do
      call = ~s({"type":"tool_use","id":"b","name":"Read","input":{"p":1}})
      result = ~s({"type":"tool_result","tool_use_id":"b","content":"x"})

      sub_agent = [
        ~s({"type":"assistant","parent_tool_use_id":"spawn","message":{"content":[#{call}]}}),
        ~s({"type":"user","parent_tool_use_id":"spawn","message":{"content":[#{result}]}}),
        ~s({"type":"stream_event","parent_tool_use_id":"spawn","event":) <>
          ~s({"type":"content_block_start","content_block":{"type":"tool_use","id":"b","name":"Read"}}})
      ]

      for line <- sub_agent do
        assert [fact] = facts(line)
        assert fact.parent_tool_use_id == "spawn"

        assert Lagrange.Engine.Roles.Model.ToolCalls.payload(fact, "Read")["parent_tool_use_id"] ==
                 "spawn"
      end

      for parent <- ["", nil] do
        line =
          ~s({"type":"assistant","parent_tool_use_id":#{Jason.encode!(parent)},) <>
            ~s("message":{"content":[#{call}]}})

        assert [fact] = facts(line)
        refute Map.has_key?(fact, :parent_tool_use_id)

        refute Map.has_key?(
                 Lagrange.Engine.Roles.Model.ToolCalls.payload(fact, "Read"),
                 "parent_tool_use_id"
               )
      end

      assert [fact] = facts(~s({"type":"assistant","message":{"content":[#{call}]}}))

      refute Map.has_key?(
               Lagrange.Engine.Roles.Model.ToolCalls.payload(fact, "Read"),
               "parent_tool_use_id"
             )
    end
  end

  defp facts(line) do
    {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)
    Lagrange.ModelAccess.Cli.Events.tool_events(event)
  end

  defp init_line do
    ~s({"type":"system","subtype":"init","apiKeySource":"none","version":"2.1.219",) <>
      ~s("model":"claude-haiku-4-5-20251001","tools":["Read","Grep","Write"]})
  end

  defp result_line do
    ~s({"type":"result","subtype":"success","is_error":false,"result":"ok",) <>
      ~s("num_turns":2,"duration_ms":10,"total_cost_usd":0.01,) <>
      ~s("usage":{"input_tokens":11,"output_tokens":3},"uuid":"terminal"})
  end
end
