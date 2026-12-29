defmodule Ops.Gates.TreeGuardsTest do
  @moduledoc "`precommit` runs the whole-tree guards a diff can break (`testing/FR-1119`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @moduletag slow: "builds the reference graph of the repository"

  alias Gatehouse.Tests.{Affected, Closure, Store}

  @root Path.expand("../../..", __DIR__)
  @named [
    "ops/test/promoted/make_the_framework_tests_open_source_ready/package_tests_test.exs",
    "ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs"
  ]

  defp plan(paths) do
    step = Enum.find(Ops.Gates.list(:precommit), &(&1.name == "tree_guards"))
    Gatehouse.Planner.plan(step, paths, fn _scope, _paths -> :skip end)
  end

  # guards: a graph of the whole repository is seconds of reads; built per test it was
  # three walks of every file at once, and a loaded node ran them past the test timeout
  # The scan cache is keyed by each file's hash, so a run reuses the last one's.
  setup_all do
    %{graph: Affected.graph(@root, Path.expand("../../tmp/tree_guards_scans", __DIR__))}
  end

  setup %{tmp_dir: dir} do
    %{store: Path.join(dir, "passes")}
  end

  @tag scenario: "testing/FR-1119/S1"
  test "S1 a package edit leaves the named guards without a pass", %{graph: graph, store: store} do
    due = Ops.Gates.Runs.tree_guards_due(graph, store)
    assert @named -- due == []

    for guard <- @named do
      closure = Closure.closure_in(graph, guard)
      assert Enum.any?(closure, &String.starts_with?(&1, "packages/lagrange_engine/lib/")), guard
      assert Enum.any?(closure, &String.starts_with?(&1, "packages/lagrange_kernel/test/")), guard
    end
  end

  @tag scenario: "testing/FR-1119/S2"
  test "S2 a recorded pass under the current key selects none", %{graph: graph, store: store} do
    guards = Ops.Gates.Runs.tree_guards_due(graph, store)
    for {_test, key} <- Closure.keys_in(graph, guards), do: Store.record(store, key)

    assert Ops.Gates.Runs.tree_guards_due(graph, store) == []
  end

  @tag scenario: "testing/FR-1119/S3"
  test "S3 the step runs for a package source and skips a docs diff" do
    assert plan(["docs/agents/gates.md"]) == :skip
    assert match?({:run, _}, plan(["packages/lagrange_engine/lib/lagrange/a.ex"]))
    assert match?({:run, _}, plan(["packages/lagrange_kernel/test/b_test.exs"]))
  end

  test "the step is load-steady: its red fails without the overload wait" do
    step = Enum.find(Ops.Gates.list(:precommit), &(&1.name == "tree_guards"))
    assert Gatehouse.Step.load(step) == :steady
  end

  test "a red run is told from its first failure on" do
    noise = "Compiling 3 files (.ex)\nGenerated lagrange_ops app\n"
    failure = "  1) test a guard (GuardTest)\n     boom\n"

    assert Ops.Gates.Runs.from_first_failure(noise <> failure) =~ ~r/\A\s*1\) test a guard/
    refute Ops.Gates.Runs.from_first_failure(noise <> failure) =~ "Compiling"
    assert Ops.Gates.Runs.from_first_failure(noise) == noise
  end
end
