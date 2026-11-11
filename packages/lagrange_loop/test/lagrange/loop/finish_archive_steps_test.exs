# protects: coding-loop/FR-270 a product's archive steps run on the archived tree before the archive commit
defmodule Lagrange.Loop.FinishArchiveStepsTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Test.ScriptedAgent

  @spec_text """
  ## ADDED Requirements

  ### Requirement: `x/FR-301` - a level

  The app SHALL keep a level.

  #### Scenario: kept {#x/FR-301/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp fixture(dir, steps) do
    config =
      "[models: [coder: \"opus\", fallback: \"sonnet\"], archive: #{inspect(steps)}]"

    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    repo!(dir, %{"c" => change}, config: config)
  end

  test "coding-loop/FR-270/S1 archive steps run before the archive commit", %{dir: dir} do
    out = Path.join(dir, "archived.txt")
    root = fixture(dir, ["ls openspec/changes/archive > #{out}"])

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}], review: [verdict("pass")])

    assert File.read!(out) =~ ~r/^\d{4}-\d{2}-\d{2}-c$/m
    assert git!(root, ["log", "-1", "--format=%s", "main^2"]) == "c: archive"

    assert git!(root, ["show", "--name-only", "--format=", "main^2"]) =~
             "openspec/changes/archive/"
  end

  test "coding-loop/FR-270/S2 a failing archive step undoes the archive and goes to a repair",
       %{dir: dir} do
    root = fixture(dir, ["echo contract test failed; exit 3"])
    head = git!(root, ["rev-parse", "main"])

    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/c1.ex" => "ok"}}, %{write: %{"lib/fix.ex" => "ok"}}],
        review: [verdict("pass")]
      )

    [_task, repair | _] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "echo contract test failed; exit 3"
    assert repair.prompt =~ "exited 3"
    assert repair.prompt =~ "contract test failed"

    wt = worktree(loop)
    assert File.dir?(Path.join(wt, "openspec/changes/c"))
    assert Path.wildcard(Path.join(wt, "openspec/changes/archive/*-c")) == []
    refute git!(wt, ["log", "--format=%s"]) =~ "c: archive"
    assert git!(wt, ["status", "--porcelain"]) == ""
    assert git!(root, ["rev-parse", "main"]) == head
  end
end
