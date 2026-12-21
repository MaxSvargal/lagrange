# protects: coding-loop/FR-10175 a converged task lands on its precommit at once, never waiting for the change's last task
defmodule Lagrange.Loop.TaskLandTest do
  use Lagrange.Loop.Case, async: true

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  test "coding-loop/FR-10175/S1 a converged task lands while a later task of its change waits",
       %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks:
          tasks([
            "1.1 Edit `lib/c1.ex` {tokens: 1000}",
            "1.2 Check the level by hand {person: machine}"
          ])
      })

    root = repo!(dir, %{"c" => change}, config: @config)

    {{:ok, _outcome, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [])

    assert [%{data: %{"task" => "1.1", "merge" => merge}}] = events(loop, "task_landed")
    assert merge == git!(root, ["rev-parse", "main"])
    assert git!(root, ["show", "main:lib/c1.ex"]) == "ok 1"
    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) == []
  end

  @precommit_finish "[models: [coder: \"opus\", fallback: \"sonnet\"], finish_gate: \"precommit\"]"

  defp two!(dir, config \\ @config) do
    change =
      planned("status: approved\n", %{
        tasks:
          tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}", "1.2 Edit `lib/c2.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    repo!(dir, %{"c" => change}, config: config)
  end

  @wait %{"kind" => "waits_on_change", "on" => "x", "evidence" => "openspec list: x in progress"}

  @tag scenario: "coding-loop/FR-10309/S1"
  test "a converged task lands while the next task of its change waits", %{dir: dir} do
    root = two!(dir)
    note = %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => @wait}

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}, %{note: note}], review: [])

    assert [%{data: %{"task" => "1.1"}}] = events(loop, "task_land_queued")
    assert [%{data: %{"task" => "1.1", "merge" => merge}}] = events(loop, "task_landed")
    assert merge == git!(root, ["rev-parse", "main"])
    assert git!(root, ["show", "main:lib/c1.ex"]) == "ok 1"
  end

  @tag scenario: "coding-loop/FR-10309/S1"
  test "a task whose tree holds a recorded pass lands with no second gate run", %{dir: dir} do
    assert landing_checks(dir, true) == 1
    assert landing_checks(dir, false) == 2
  end

  defp landing_checks(dir, record?) do
    root = two!(Path.join(dir, "record-#{record?}"), @precommit_finish)
    test = self()
    note = %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => @wait}

    check = fn wt, _gate, _base, _opts ->
      check = check(wt)
      if record? and check.passed, do: Gatehouse.Gates.record_pass(wt, check.tree)
      send(test, {:task_tree_check, check.tree})
      check
    end

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}, %{note: note}],
        review: [],
        check: check
      )

    assert [%{data: %{"merge" => merge}}] = events(loop, "task_landed")
    tree = git!(root, ["rev-parse", merge <> "^2^{tree}"])
    Enum.count(checked([]), &(&1 == tree))
  end

  defp checked(trees) do
    receive do
      {:task_tree_check, tree} -> checked([tree | trees])
    after
      0 -> trees
    end
  end

  @tag scenario: "coding-loop/FR-10309/S1"
  test "two tasks of one change land one after the other", %{dir: dir} do
    root = two!(dir)

    {{:ok, _outcome, loop}, _} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/c1.ex" => "ok 1"}}, %{write: %{"lib/c2.ex" => "ok 2"}}],
        review: [verdict("pass"), verdict("pass")]
      )

    assert [%{data: %{"task" => "1.1", "merge" => first}} | _] = events(loop, "task_landed")
    assert git!(root, ["show", "#{first}:lib/c1.ex"]) == "ok 1"
    assert git!(root, ["show", "main:lib/c2.ex"]) == "ok 2"
    assert git!(root, ["log", "--format=%H", "#{first}..main^2", "--", "lib/c1.ex"]) == ""
  end
end
