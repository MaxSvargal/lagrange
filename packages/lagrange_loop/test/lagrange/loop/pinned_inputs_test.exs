defmodule Lagrange.Loop.PinnedInputsTest do
  # protects: coding-loop/FR-298 the finish gate's rehearsal commits only the
  # files the rehearsal wrote; any other uncommitted file is kept under the
  # loop's ref and named in the `rehearsed` event, never committed.
  use Lagrange.Loop.Case, async: true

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

  defp change(lib),
    do:
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Add `#{lib}` {tokens: 1000}"]),
        spec: @spec_text
      })

  defp repo(dir, lib),
    do:
      repo!(dir, %{"c" => change(lib)},
        config: @config,
        files: %{@lib => "defmodule Runner do\nend\n"}
      )

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  # The first prepush asks for a rehearsal and finds a stray file beside it.
  defp asks_once(before) do
    {:ok, asked} = Agent.start_link(fn -> false end)

    fn wt, gate, _base, _opts ->
      if gate == "prepush" and not Agent.get_and_update(asked, &{&1, true}) do
        before.(wt)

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

  defp stray(wt), do: write!(wt, "lib/stray.ex", "defmodule Stray do\nend\n")

  defp finish!(dir, root, steps, before) do
    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [],
        agent_opts: [script: ScriptedAgent.start(steps), executable: cli!(dir)],
        check: asks_once(before),
        review: [verdict("pass")]
      )

    loop
  end

  # `lib/stray.ex` is in no commit of main, and in the tree of the ref the event names.
  defp assert_kept(root, loop) do
    refute git!(root, ["log", "--name-only", "--format=", "main"]) =~ "lib/stray.ex"

    assert [%{data: %{"kept" => ref, "stray" => ["lib/stray.ex"]}}] =
             Enum.filter(events(loop, "rehearsed"), & &1.data["stray"])

    assert ref =~ "refs/loop/#{String.slice(loop.id, 0, 8)}/"
    assert git!(root, ["show", "--name-only", "--format=", ref]) =~ "lib/stray.ex"
  end

  @tag scenario: "coding-loop/FR-298/S5"
  test "the rehearsal commits only its own files", %{dir: dir} do
    root = repo(dir, "lib/a.ex")

    before = fn wt ->
      tree = git!(wt, ["rev-parse", "HEAD:packages/lagrange_loop/lib"])
      File.write!(Path.join(wt, @text), "tree: #{tree}\noutcome: converged\n")
      stray(wt)
    end

    loop = finish!(dir, root, [%{write: %{"lib/a.ex" => "defmodule A do end\n"}}], before)

    assert_kept(root, loop)

    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c/rehearsal.txt")) != []
  end

  @tag scenario: "coding-loop/FR-298/S5"
  test "a rehearsal run by the finish commits only its own files", %{dir: dir} do
    root = repo(dir, @lib)

    steps = [
      %{write: %{@lib => "defmodule Runner do\n  def x, do: 1\nend\n"}},
      %{write: %{"lib/a.ex" => "defmodule A do end\n"}}
    ]

    loop = finish!(dir, root, steps, &stray/1)

    assert_kept(root, loop)
    assert "c: rehearsal" in (root |> git!(["log", "--format=%s", "main"]) |> String.split("\n"))
  end
end
