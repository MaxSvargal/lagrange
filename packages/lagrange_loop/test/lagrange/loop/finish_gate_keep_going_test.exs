defmodule Lagrange.Loop.FinishGateKeepGoingTest do
  # protects: coding-loop/FR-1981 the repair of a product's full-proof finish gate names every red lane;
  # a loop that names none finishes on precommit.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  defp fixture(dir) do
    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")

    repo!(dir, %{"c" => planned("status: approved\n", %{tasks: ticked, spec: @spec_text})},
      config: "[finish_gate: \"prepush\", models: [coder: \"opus\", fallback: \"sonnet\"]]",
      files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => @keyed}
    )
  end

  @lanes [
    %{step: "test", file: "test/a_test.exs", line: 3, message: "lane a: ** (RuntimeError) a"},
    %{step: "test", file: "test/b_test.exs", line: 7, message: "lane b: ** (RuntimeError) b"}
  ]

  @tag scenario: "coding-loop/FR-1981/S1"
  test "the repair of a two-lane red names both lanes", %{dir: dir} do
    {_envs, loop, script} = run(dir)

    assert [repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "test/a_test.exs:3 lane a: ** (RuntimeError) a"
    assert repair.prompt =~ "test/b_test.exs:7 lane b: ** (RuntimeError) b"
    assert [%{data: %{"text" => text}}] = events(loop, "finish_repair")
    assert text =~ "lane a" and text =~ "lane b"
  end

  test "a loop that names no finish gate finishes on its affected gate, precommit", %{dir: dir} do
    config = Lagrange.Loop.Config.load(dir)
    assert config[:finish_gate] == "precommit"
    assert config[:finish_gate] == config[:gate]
  end

  defp run(dir) do
    root = fixture(dir)
    {:ok, seen} = Agent.start_link(fn -> [] end)

    check = fn wt, gate, _base, opts ->
      c = check(wt)

      if gate == "prepush" do
        Agent.update(seen, &[Keyword.get(opts, :env, []) | &1])
        red = not File.exists?(Path.join(wt, "lib/fixed.ex"))
        findings = if red, do: @lanes ++ c.findings, else: c.findings
        %{c | findings: findings, passed: findings == [], failing: Enum.map(findings, & &1.step)}
      else
        c
      end
    end

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/fixed.ex" => "ok"}}],
        review: [verdict("pass")],
        check: check
      )

    {Agent.get(seen, & &1), loop, script}
  end
end
