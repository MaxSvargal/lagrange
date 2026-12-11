defmodule LiveOptimistic.JSTest do
  # guards: the client cache and the outbox hold to their node tests
  use ExUnit.Case, async: true

  @js Path.expand("../../assets/js", __DIR__)

  for scenario <- ~w(
        web-shell/FR-1956/S1 web-shell/FR-1956/S2 web-shell/FR-1957/S1 web-shell/FR-1957/S2
        web-shell/FR-1959/S1 web-shell/FR-1959/S2 web-shell/FR-1960/S1 web-shell/FR-1960/S2
      ) do
    @tag scenario: scenario
    test "the node tests of #{scenario} pass" do
      node = System.find_executable("node") || flunk("node is not on PATH")
      files = Path.wildcard(Path.join(@js, "*.test.js"))
      pattern = "^" <> unquote(scenario) <> " "

      {output, status} =
        System.cmd(node, ["--test", "--test-name-pattern", pattern | files],
          stderr_to_stdout: true
        )

      assert status == 0, output
      assert output =~ ~r/^ok \d+ - #{unquote(scenario)} /m, output
    end
  end
end
