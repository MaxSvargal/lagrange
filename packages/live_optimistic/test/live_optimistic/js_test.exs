defmodule LiveOptimistic.JSTest do
  # guards: the client cache and the outbox hold to their node tests
  use ExUnit.Case, async: true

  @js Path.expand("../../assets/js", __DIR__)

  @tag scenario: "web-shell/FR-1956/S1"
  test "the node tests of web-shell/FR-1956/S1 pass", do: node_tests!("web-shell/FR-1956/S1")

  @tag scenario: "web-shell/FR-1956/S2"
  test "the node tests of web-shell/FR-1956/S2 pass", do: node_tests!("web-shell/FR-1956/S2")

  @tag scenario: "web-shell/FR-1957/S1"
  test "the node tests of web-shell/FR-1957/S1 pass", do: node_tests!("web-shell/FR-1957/S1")

  @tag scenario: "web-shell/FR-1957/S2"
  test "the node tests of web-shell/FR-1957/S2 pass", do: node_tests!("web-shell/FR-1957/S2")

  @tag scenario: "web-shell/FR-1959/S1"
  test "the node tests of web-shell/FR-1959/S1 pass", do: node_tests!("web-shell/FR-1959/S1")

  @tag scenario: "web-shell/FR-1959/S2"
  test "the node tests of web-shell/FR-1959/S2 pass", do: node_tests!("web-shell/FR-1959/S2")

  @tag scenario: "web-shell/FR-1960/S1"
  test "the node tests of web-shell/FR-1960/S1 pass", do: node_tests!("web-shell/FR-1960/S1")

  @tag scenario: "web-shell/FR-1960/S2"
  test "the node tests of web-shell/FR-1960/S2 pass", do: node_tests!("web-shell/FR-1960/S2")

  defp node_tests!(scenario) do
    node = System.find_executable("node") || flunk("node is not on PATH")
    files = Path.wildcard(Path.join(@js, "*.test.js"))

    {output, status} =
      System.cmd(
        node,
        ["--test", "--test-reporter=tap", "--test-name-pattern", "^#{scenario} " | files],
        stderr_to_stdout: true
      )

    assert status == 0, output
    assert output =~ ~r/^ok \d+ - #{scenario} /m, output
  end
end
