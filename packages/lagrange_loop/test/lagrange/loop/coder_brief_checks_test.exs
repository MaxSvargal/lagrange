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

    assert prompt =~
             "- sync_reason: lib/a.ex:3 a `# Sync:` comment names no reason\n  fix: give each `# Sync:` comment its reason\n"
  end

  test "a task naming no test file gets the contract test of its scenario as its check", %{
    dir: dir
  } do
    body = "## 2. Work\n\n- [ ] 2.1 Handle the thing for `fixture-x/FR-009/S1`\n"

    contract =
      "scenarios:\n  - id: fixture-x/FR-009/S1\n    test: test/y_test.exs\n    app: lagrange_x\n"

    prompt = brief(repo!(dir, %{"chg" => %{tasks: body, spec: @spec_md, contract: contract}}))

    assert prompt =~
             "Your check: `mix test packages/lagrange_x/test/y_test.exs`, run as `mix lagrange.focus packages/lagrange_x/test/y_test.exs`"
  end

  test "a task naming no test and no scenario still gets its check line", %{dir: dir} do
    prompt = brief(repo!(dir, %{"chg" => %{tasks: tasks(["1.1 Tidy the thing"])}}))

    assert prompt =~ "Your check: "
    assert prompt =~ "mix lagrange.where"
  end

  test "a stopping rule quotes the finding it cites and keeps its whole fix", %{dir: dir} do
    root = root(dir)

    fix =
      "the test above: put its assertions back, or change the code it covers; a deliberate rewrite is a person's word, recorded by `mix gatehouse.instruct --covers PATHS --words TEXT`"

    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: "old",
        kind: "gate_run",
        data: %{
          "task" => "1.1",
          "gate" => "precommit",
          "outcome" => "red",
          "findings" => [
            %{
              "step" => "test_integrity",
              "file" => "test/a_test.exs",
              "line" => 12,
              "message" => "an assertion was removed\nsecond line",
              "fix" => fix
            }
          ]
        }
      },
      action: :record
    )

    prompt = brief(root)

    assert prompt =~
             "- test_integrity: test/a_test.exs:12 an assertion was removed\n  fix: #{fix}\n"
  end
end
