defmodule Lagrange.ModelAccess.EngineHarnessTest do
  @moduledoc """
  The harness adapter's translation loses nothing the transcript reads
  (`engine/FR-441`): folding the translated `Harness.Event`s answers every
  transcript read the same as the original decoded lines.
  """
  use ExUnit.Case, async: true
  # guards: engine/FR-441 -- the harness port's events carry every field the transcript folds
  use ExUnitProperties

  setup do
    Lagrange.Engine.Test.bind(Lagrange.Engine.Harness, Lagrange.ModelAccess.EngineHarness)
  end

  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Harness.Event
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Cli.Events
  alias Lagrange.ModelAccess.EngineHarness

  @tag subject: "Lagrange.ModelAccess.Cli.Events/translated-events-fold-same-transcript"
  property "translated events fold to the same transcript as the original lines" do
    check all(raws <- list_of(harness_event(), max_length: 12)) do
      folded = EngineHarness.fold(Enum.map(raws, &Jason.encode!/1))

      assert Enum.all?(folded, &match?(%Event{}, &1))
      assert Enum.map(folded, &Wire.raw/1) == raws
      assert Enum.map(folded, & &1.kind) == Enum.map(raws, &kind/1)
      assert Enum.map(folded, &Wire.subtype/1) == Enum.map(raws, &subtype/1)

      assert Wire.raw_result(folded) == Wire.raw_result(raws)
      assert Wire.failed?(folded) == Wire.failed?(raws)
      assert Wire.permission_denials(folded) == Wire.permission_denials(raws)
      assert Wire.account(folded) == Wire.account(raws)

      raw_lines = Enum.map(folded, &Wire.raw/1)
      assert Harness.tool_events(raw_lines) == Events.tool_events(raws)

      assert Enum.flat_map(raw_lines, &Harness.block_deltas/1) ==
               Enum.flat_map(raws, &Events.block_deltas/1)

      assert Harness.sub_agent_turns(raw_lines) == Events.sub_agent_turns(raws)
    end
  end

  defp kind(raw) do
    cond do
      Events.init_event?(raw) -> :init
      raw["type"] == "system" -> :system
      raw["type"] == "result" -> :result
      raw["type"] == "stream_event" -> :stream
      raw["type"] == "assistant" -> :assistant
      raw["type"] == "user" -> :user
      true -> :other
    end
  end

  defp subtype(%{"subtype" => subtype}) when is_binary(subtype), do: subtype
  defp subtype(_raw), do: nil

  defp harness_event do
    one_of([
      init_event(),
      lifecycle_event(),
      result_event(),
      stream_event(),
      assistant_event(),
      user_event(),
      constant(%{"type" => "rate_limit_event", "retry_after" => 3})
    ])
  end

  defp init_event do
    gen all(
          source <- member_of(["none", "ANTHROPIC_API_KEY", nil]),
          model <- member_of(["claude-opus-5", "claude-sonnet-5", nil]),
          version <- member_of(["2.1.219", "2.1.238", nil])
        ) do
      %{"type" => "system", "subtype" => "init"}
      |> put_present("apiKeySource", source)
      |> put_present("model", model)
      |> put_present("claude_code_version", version)
    end
  end

  defp lifecycle_event do
    gen all(subtype <- member_of(Events.harness_subtypes() ++ ["something_new"])) do
      %{"type" => "system", "subtype" => subtype, "attempt" => 2}
    end
  end

  defp result_event do
    gen all(
          subtype <- member_of(["success", "error_max_turns", "error_during_execution", nil]),
          is_error <- member_of([true, false, nil]),
          usage <- one_of([constant(nil), usage_map()]),
          cost <- member_of([0.12, nil]),
          denials <- member_of([[%{"tool_name" => "WebFetch"}], nil])
        ) do
      %{"type" => "result"}
      |> put_present("subtype", subtype)
      |> put_present("is_error", is_error)
      |> put_present("usage", usage)
      |> put_present("total_cost_usd", cost)
      |> put_present("permission_denials", denials)
    end
  end

  defp usage_map do
    gen all(input <- integer(0..5000), output <- integer(0..5000)) do
      %{"input_tokens" => input, "output_tokens" => output}
    end
  end

  defp stream_event do
    gen all(
          block <- member_of(["text_delta", "thinking_delta"]),
          text <- string(:alphanumeric, max_length: 12)
        ) do
      key = if block == "text_delta", do: "text", else: "thinking"

      %{
        "type" => "stream_event",
        "event" => %{"type" => "content_block_delta", "delta" => %{"type" => block, key => text}}
      }
    end
  end

  defp assistant_event do
    gen all(name <- member_of(["Agent", "Task", "Read"])) do
      %{
        "type" => "assistant",
        "message" => %{
          "content" => [%{"type" => "tool_use", "id" => "t1", "name" => name, "input" => %{}}]
        }
      }
    end
  end

  defp user_event do
    gen all(error <- member_of([true, false])) do
      %{
        "type" => "user",
        "message" => %{
          "content" => [%{"type" => "tool_result", "tool_use_id" => "t1", "is_error" => error}]
        }
      }
    end
  end

  defp put_present(event, _key, nil), do: event
  defp put_present(event, key, value), do: Map.put(event, key, value)
end
