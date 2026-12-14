defmodule Lagrange.Loop.CoderRulesTest do
  # protects: coding-loop/FR-2187 the coder prompt names the product's rules,
  # after the platform's source rules, the same for every session of a loop start.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config

  @rule ~s({"kit_case", "a new test file uses LagrangeTestKit.DataCase"})

  @tag scenario: "coding-loop/FR-2187/S1"
  test "product rules reach every coder prompt after raw_ecto", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        config: "[coder_rules: [#{@rule}]]"
      )

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    [first, second] = ScriptedAgent.requests(script)
    line = "- kit_case: a new test file uses LagrangeTestKit.DataCase\n"
    assert first.system =~ "`raw_ecto`: the Ash spelling, never `Repo` or `Ecto.Query`\n" <> line
    assert second.system == first.system
  end

  @tag scenario: "coding-loop/FR-2187/S2"
  test "a malformed rule list is refused naming the entry" do
    assert_raise ArgumentError, ~r/kit_case/, fn ->
      Config.validate(coder_rules: [{"kit_case", 7}])
    end

    assert_raise ArgumentError, ~r/kit_case: its fix is longer than 200/, fn ->
      Config.validate(coder_rules: [{"kit_case", String.duplicate("x", 201)}])
    end

    assert_raise ArgumentError, ~r/more than 30/, fn ->
      Config.validate(coder_rules: for(n <- 1..31, do: {"r#{n}", "fix"}))
    end

    assert Config.validate(coder_rules: [{"kit_case", "fix"}])[:coder_rules] == [
             {"kit_case", "fix"}
           ]
  end
end
