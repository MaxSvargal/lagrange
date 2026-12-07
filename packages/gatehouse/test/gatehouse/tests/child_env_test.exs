defmodule Gatehouse.Tests.ChildEnvTest do
  # protects: a child `mix` or `elixir` a test starts never inherits the
  # parent's LAGRANGE_GATE, LAGRANGE_TEST_KIT_MOUNT, GATEHOUSE_TEST_PASSES or
  # MIX_TEST_PARTITION, and a value the caller names for one of them wins.
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.ChildEnv

  @cleared [
    {"LAGRANGE_GATE", nil},
    {"LAGRANGE_TEST_KIT_MOUNT", nil},
    {"GATEHOUSE_TEST_PASSES", nil},
    {"MIX_TEST_PARTITION", nil}
  ]

  @examples [
    {"nothing given clears the four", [], @cleared},
    {"another name is kept after the four", [{"MIX_ENV", "test"}],
     @cleared ++ [{"MIX_ENV", "test"}]},
    {"a named gate variable keeps the caller's value, once",
     [{"LAGRANGE_GATE", "prepush"}, {"MIX_TEST_PARTITION", "p-1"}],
     [
       {"LAGRANGE_TEST_KIT_MOUNT", nil},
       {"GATEHOUSE_TEST_PASSES", nil},
       {"LAGRANGE_GATE", "prepush"},
       {"MIX_TEST_PARTITION", "p-1"}
     ]}
  ]

  @tag subject: "testing/FR-908/a-test-child-run-clears-the-gate-variables"
  test "env/1 clears the gate variables and lets the caller's pairs win" do
    for {name, given, expected} <- @examples do
      assert ChildEnv.env(given) == expected, name
    end

    assert ChildEnv.env() == @cleared
  end
end
