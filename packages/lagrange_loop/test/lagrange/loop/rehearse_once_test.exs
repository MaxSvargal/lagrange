# protects: coding-loop/FR-288 the finish rehearses once per tree
defmodule Lagrange.Loop.RehearseOnceTest do
  use Lagrange.Loop.Case, async: false

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @lib "packages/lagrange_loop/lib/lagrange/loop/runner.ex"
  @text "openspec/changes/c/rehearsal.txt"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  defp asks_once do
    {:ok, asked} = Agent.start_link(fn -> false end)

    fn wt, gate, _base, _opts ->
      if gate == "prepush" and not Agent.get_and_update(asked, &{&1, true}) do
        finding = %{
          step: "loop.rehearsal",
          file: nil,
          line: nil,
          message:
            "#{@text} is missing or rehearsed another tree: run mix lagrange.loop rehearse c",
          fix: "mix lagrange.loop rehearse CHANGE"
        }

        %{check(wt) | passed: false, failing: ["loop.rehearsal"], findings: [finding]}
      else
        check(wt)
      end
    end
  end

  @tag scenario: "coding-loop/FR-288/S1"
  test "a rehearsal recorded for the current lib tree runs no rehearsal turn", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Add `lib/a.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    root =
      repo!(dir, %{"c" => change},
        config: @config,
        files: %{@lib => "defmodule Runner do\nend\n"}
      )

    tree = git!(root, ["rev-parse", "HEAD:packages/lagrange_loop/lib"])
    File.write!(Path.join(root, @text), "tree: #{tree}\noutcome: converged\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c: rehearsal"])

    script =
      ScriptedAgent.start([
        %{write: %{"lib/a.ex" => "defmodule A do end\n"}},
        %{write: %{"lib/b.ex" => "defmodule B do end\n"}}
      ])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [],
        agent_opts: [script: script, executable: cli!(dir)],
        check: asks_once(),
        review: [verdict("pass")]
      )

    assert [_task] = ScriptedAgent.requests(script)
    assert events(loop, "rehearsed") == []
  end
end
