defmodule Lagrange.Loop.CoderBriefChecksTest do
  # protects: coding-loop/FR-1982 the coder brief names the focused `mix test`
  # of the task's test files, never `gatehouse.affected`; coding-loop/FR-1983
  # it lists the gate rules that stopped coders in recent tasks.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  @spec_md """
  #### Scenario: a thing {#fixture-x/FR-009/S1}
  - **WHEN** a thing happens
  - **THEN** it is handled
  """

  defp root(dir) do
    body =
      "## 2. Work\n\n- [ ] 2.1 Handle the thing in `test/x_test.exs` for `fixture-x/FR-009/S1`\n"

    repo!(dir, %{"chg" => %{tasks: body, spec: @spec_md}})
  end

  defp brief(root) do
    {{:ok, :converged, _}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    first.prompt
  end

  @tag scenario: "coding-loop/FR-1982/S1"
  test "the brief names the focused mix test of the task's test file", %{dir: dir} do
    prompt = brief(root(dir))

    assert prompt =~ "mix test test/x_test.exs"
    refute prompt =~ "gatehouse.affected"
  end

  @tag scenario: "coding-loop/FR-1983/S1"
  test "a rule that stopped two coders is named with its fix", %{dir: dir} do
    root = root(dir)

    for task <- ["1.1", "1.2"] do
      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: "old",
          kind: "gate_run",
          data: %{
            "task" => task,
            "gate" => "precommit",
            "outcome" => "red",
            "findings" => [
              %{
                "step" => "sync_reason",
                "message" => "lib/a.ex:3 a `# Sync:` comment names no reason",
                "fix" => "give each `# Sync:` comment its reason"
              }
            ]
          }
        },
        action: :record
      )
    end

    prompt = brief(root)

    assert prompt =~ "Gate rules that stopped coders"

    assert prompt =~
             "The runner runs these gates after your turn, so never run `mix openspec.check`"

    assert prompt =~ "sync_reason: give each `# Sync:` comment its reason"
  end
end
