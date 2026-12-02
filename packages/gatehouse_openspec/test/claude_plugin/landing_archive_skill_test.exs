defmodule Gatehouse.OpenSpec.ClaudePlugin.LandingArchiveSkillTest do
  # protects: verification/FR-1301 the reviewer's landing archives through the one command
  use ExUnit.Case, async: true

  @landing Path.expand(
             "../../priv/claude_plugin/skills/lagrange-reviewer/references/landing.md",
             __DIR__
           )

  test "the landing archives with mix gatehouse.openspec.archive and no separate lock write" do
    landing = File.read!(@landing)

    assert landing =~ "mix gatehouse.openspec.archive CHANGE"
    refute landing =~ "openspec.lock --write"
    refute landing =~ "openspec archive CHANGE"
    refute landing =~ "archive_index --write"
  end
end
