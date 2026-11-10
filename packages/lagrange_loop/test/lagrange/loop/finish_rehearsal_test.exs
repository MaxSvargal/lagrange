# protects: coding-loop/FR-252 the finish rehearses a loop change itself and sends a coder only what it can fix
defmodule Lagrange.Loop.FinishRehearsalTest do
  use Lagrange.Loop.Case, async: false

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @lib "packages/lagrange_loop/lib/lagrange/loop/runner.ex"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @blocked %{
    note: %{
      "partial" => true,
      "done" => "nothing",
      "learned" => "nothing",
      "fragile" => "nothing",
      "next" => "nothing",
      "blocked" => "the rehearsal turn cannot write"
    }
  }

  defp fixture(dir) do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `#{@lib}` {tokens: 1000}"]),
        spec: @spec_text
      })

    repo!(dir, %{"c" => change},
      config: @config,
      files: %{@lib => "defmodule Runner do\nend\n"}
    )
  end

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  defp rehearsed?(wt) do
    File.exists?(Path.join(wt, "openspec/changes/c/rehearsal.txt")) or
      Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c/rehearsal.txt")) != []
  end

  defp archived?(wt), do: Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) != []

  defp red_until_rehearsed(at) do
    fn wt, gate, _base, _opts ->
      if gate == "prepush" and at.(wt) and not rehearsed?(wt) do
        %{
          check(wt)
          | passed: false,
            failing: ["loop.rehearsal"],
            findings: [
              %{
                step: "loop.rehearsal",
                file: nil,
                line: nil,
                message:
                  "openspec/changes/c/rehearsal.txt is missing or rehearsed another tree: " <>
                    "run mix lagrange.loop rehearse c",
                fix: "mix lagrange.loop rehearse CHANGE"
              }
            ]
        }
      else
        check(wt)
      end
    end
  end

  defp loop!(dir, root, steps, at) do
    script = ScriptedAgent.start(steps)

    {result, _} =
      run_loop(root, ["c"], [],
        agent_opts: [script: script, executable: cli!(dir)],
        check: red_until_rehearsed(at),
        review: [verdict("pass")]
      )

    {result, script}
  end

  test "coding-loop/FR-252/S1 a converged rehearsal is committed and the change lands",
       %{dir: dir} do
    root = fixture(dir)

    steps = [
      %{write: %{@lib => "defmodule Runner do\n  def x, do: 1\nend\n"}},
      %{write: %{"lib/a.ex" => "defmodule A do end\n"}}
    ]

    {{:ok, :converged, loop}, script} = loop!(dir, root, steps, fn _ -> true end)

    [_task, rehearsal] = ScriptedAgent.requests(script)
    refute String.starts_with?(rehearsal.cwd, loop.worktree)

    assert "c: rehearsal" in String.split(
             git!(root, ["log", "--format=%s", "main^1..main^2"]),
             "\n"
           )

    [text] = Path.wildcard(Path.join(root, "openspec/changes/archive/*-c/rehearsal.txt"))
    assert File.read!(text) =~ ~r/^tree: \w+$/m
    assert File.read!(text) =~ ~r/^outcome: converged$/m
    assert Enum.map(runs(loop), & &1.task) == ["1.1"]
    assert [%{data: %{"verdict" => "pass"}}] = events(loop, "reviewed")
    assert [%{data: %{"outcome" => "converged"}}] = events(loop, "rehearsed")
  end

  test "coding-loop/FR-252/S2 a rehearsal that does not converge goes to a repair with its outcome",
       %{dir: dir} do
    root = fixture(dir)
    head = git!(root, ["rev-parse", "main"])

    steps = [
      %{write: %{@lib => "defmodule Runner do\n  def x, do: 1\nend\n"}},
      @blocked,
      %{write: %{"lib/fix.ex" => "ok"}},
      @blocked
    ]

    {{:ok, :waiting, loop}, script} = loop!(dir, root, steps, &archived?/1)

    [_task, _rehearsal, repair, _again] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "the rehearsal of c did not converge"
    assert repair.prompt =~ "the rehearsal ended waiting"
    refute repair.prompt =~ "mix lagrange.loop rehearse"
    assert "finish-1" in Enum.map(runs(loop), & &1.task)
    assert git!(root, ["rev-parse", "main"]) == head
  end
end
