# protects: coding-loop/FR-610 a --from whose loop has no branch for a named change is refused before any loop is recorded
defmodule Lagrange.Loop.RunnerFromTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop

  require Ash.Query

  defp loops(root),
    do: Loop |> Ash.Query.filter(repo_root == ^root) |> Ash.read!() |> Enum.map(& &1.id)

  @tag scenario: "coding-loop/FR-610/S1"
  test "a loop that never made its branch is refused before a loop is recorded", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 First"])}})

    old =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

    run = String.slice(old.id, 0, 8)
    before = loops(root)

    error =
      assert_raise ArgumentError, fn ->
        run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], from: run)
      end

    assert error.message =~ run
    assert error.message =~ "loop/c/#{run}"
    assert error.message =~ "mix lagrange.loop run c"
    assert loops(root) == before
  end

  test "the second named change's missing branch is refused too", %{dir: dir} do
    root =
      repo!(dir, %{"a" => %{tasks: tasks(["1.1 First"])}, "b" => %{tasks: tasks(["1.1 First"])}})

    {{:ok, _, first}, _} =
      run_loop(root, ["a", "b"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    run = String.slice(first.id, 0, 8)
    git!(worktree(first), ["switch", "-q", "loop/a/#{run}"])
    git!(root, ["branch", "-D", "loop/b/#{run}"])
    before = loops(root)

    error =
      assert_raise ArgumentError, fn ->
        run_loop(root, ["a", "b"], [], from: run)
      end

    assert error.message =~ "loop/b/#{run}"
    refute error.message =~ "loop/a/#{run}"
    assert error.message =~ "mix lagrange.loop run a b"
    assert loops(root) == before
  end
end

defmodule Lagrange.Loop.RunnerFromBranchTest do
  # protects: coding-loop/FR-2231 a run continued from a named branch validates its
  # change in that branch's tree, so a change only the branch holds starts.
  use Lagrange.Loop.Case, async: true

  @tag scenario: "coding-loop/FR-2231/S4"
  test "a change only the from branch holds passes the preflight", %{dir: dir} do
    root = repo!(dir, %{})
    git!(root, ["switch", "-q", "-c", "repair/r"])
    write!(root, "openspec/changes/r/tasks.md", tasks(["1.1 Fix main"]))
    write!(root, "openspec/changes/r/.openspec.yaml", "schema: lagrange\nstatus: approved\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "repair change"])
    git!(root, ["switch", "-q", "main"])
    test = self()

    validate = fn extract, change ->
      held = File.dir?(Path.join([extract, "openspec", "changes", change]))
      send(test, {:validated, change, held})
      if held, do: :ok, else: {:error, "#{change} is not in the tree"}
    end

    run_loop(root, ["r"], [%{write: %{"lib/a.ex" => "a"}}],
      from: %{"r" => "repair/r"},
      preflight: [validate: validate, database: fn -> :ok end]
    )

    assert_received {:validated, "r", true}
  end
end
