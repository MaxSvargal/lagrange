defmodule Lagrange.Loop.SettingsLayerTest do
  # protects: the loop's settings layer keeps the soft-limit hook and gives a
  # Bash call a 10-minute default timeout and a 1-hour ceiling, so a gate the
  # harness backgrounds is not killed at the 2-minute default.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Prompt

  @tag scenario: "coding-loop/FR-053/S8"
  test "settings carry the Bash timeouts and keep the PostToolUse hook" do
    settings = JSON.decode!(Prompt.settings())

    assert settings["env"] == %{
             "BASH_DEFAULT_TIMEOUT_MS" => "600000",
             "BASH_MAX_TIMEOUT_MS" => "3600000"
           }

    assert [%{"hooks" => [%{"command" => command}]}] = settings["hooks"]["PostToolUse"]
    assert command =~ "LAGRANGE_LOOP_SOFT"
  end
end
