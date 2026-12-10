# protects: coding-loop/FR-270 a product's archive steps run on the archived tree before the archive commit
defmodule Lagrange.Loop.FinishArchiveStepsTest do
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

  @tag scenario: "coding-loop/FR-270/S1"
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

  @tag scenario: "coding-loop/FR-270/S2"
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

  @tag scenario: "coding-loop/FR-270/S3"
  test "coding-loop/FR-270/S3 a contract test broken by the move reaches the coder with the move named",
       %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text,
        files: %{
          "openspec/changes/c/contract/a_test.exs" => "../../../../test/fixtures/a.txt\n",
          "test/fixtures/a.txt" => "a\n",
          "test/c_test.exs" =>
            "defmodule CTest do\n  use ExUnit.Case\n\n  @tag scenario: \"#{@req}/S1\"\n  test \"kept\", do: assert(true)\nend\n"
        }
      })

    root =
      repo!(dir, %{"c" => change}, config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]")

    head = git!(root, ["rev-parse", "main"])

    contract = fn wt ->
      for test <- Path.wildcard(Path.join(wt, "openspec/changes/**/contract/a_test.exs")),
          rel = String.trim(File.read!(test)),
          not File.exists?(Path.expand(rel, Path.dirname(test))) do
        %{step: "test", file: nil, line: nil, message: "a_test.exs: no file #{rel}", fix: nil}
      end
    end

    check = fn wt, gate, _base, _opts ->
      c = check(wt)
      findings = if gate == "prepush", do: c.findings ++ contract.(wt), else: c.findings
      %{c | findings: findings, passed: findings == [], failing: Enum.map(findings, & &1.step)}
    end

    {{:ok, :waiting, _loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/c1.ex" => "ok"}}, %{write: %{"lib/fix.ex" => "ok"}}],
        review: [verdict("pass"), verdict("pass")],
        check: check
      )

    [_task, repair | _] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "a_test.exs: no file ../../../../test/fixtures/a.txt"
    assert repair.prompt =~ "openspec/changes/archive/"
    assert git!(root, ["rev-parse", "main"]) == head

    refute Lagrange.Loop.Finish.repair_task("c", :review, [], 1).text =~
             "openspec/changes/archive/"
  end
end
