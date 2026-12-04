defmodule Gatehouse.OpenSpec.ClaudePluginCompactionTest do
  @moduledoc """
  The orchestrator skill keeps its own context lean and is never told to
  leave its window before a compaction (`coding-loop/FR-226`).
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-226 the orchestrator keeps its context lean.

  @orchestrator Path.expand("../priv/claude_plugin/skills/lagrange-orchestrator", __DIR__)

  @tag scenario: "coding-loop/FR-226/S8"
  test "the orchestrator keeps its context lean" do
    files = Path.wildcard(Path.join(@orchestrator, "**/*.md"))
    text = files |> Enum.map_join("\n", &File.read!/1) |> String.replace(~r/\s+/, " ")

    assert text =~ "send a bulky read to a subagent"
    assert text =~ "clear a stale tool result"

    for file <- files do
      refute File.read!(file) |> String.replace(~r/\s+/, " ") =~
               ~r/hand off before (a|the|any) (client )?compact/i,
             file
    end
  end
end
