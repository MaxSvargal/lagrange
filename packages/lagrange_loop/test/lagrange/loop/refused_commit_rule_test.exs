# protects: coding-loop/FR-1627 a hook-refused commit of a run behind its base is merged and committed again by rule
defmodule Lagrange.Loop.RefusedCommitRuleTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Git

  defp note,
    do: %{"done" => "did it", "fragile" => "nothing", "next" => "next", "subject" => "Edit a"}

  # A pre-commit hook that refuses a staged tree without `fix.txt` and counts its calls.
  defp hook!(root, dir) do
    hooks = Path.join(dir, "hooks")
    calls = Path.join(dir, "hook_calls")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "pre-commit")

    File.write!(hook, """
    #!/bin/sh
    echo call >> "#{calls}"
    if ! git cat-file -e :fix.txt 2>/dev/null; then
      echo "pre-commit: the tree holds no fix.txt" >&2
      exit 1
    fi
    """)

    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    calls
  end

  defp calls(file), do: file |> File.read!() |> String.split("\n", trim: true) |> length()

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "--no-verify", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  # Runs task 1.1, the base moving to a commit that adds `landed` during the turn.
  defp run!(dir, landed) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    calls = hook!(root, dir)
    a = git!(root, ["rev-parse", "HEAD"])
    test = self()

    move =
      case landed do
        nil -> fn _ -> :ok end
        path -> fn _ -> send(test, {:moved, land!(root, path, "landed\n")}) end
      end

    {{:ok, outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, run: move, note: note()}])

    [run] = runs(loop)
    %{root: root, loop: loop, run: run, outcome: outcome, a: a, calls: calls}
  end

  @tag scenario: "coding-loop/FR-1627/S1"
  test "a refusal the moved base fixes is merged and committed again", %{dir: dir} do
    %{root: root, loop: loop, run: run, a: a} = run!(dir, "fix.txt")
    assert_received {:moved, b}

    refute run.state == :waiting
    assert {:ok, _} = Git.run(root, ["merge-base", "--is-ancestor", b, run.branch])
    assert [_task] = subjects(root, run.branch)
    assert git!(root, ["show", "#{run.branch}:lib/a.ex"]) == "a"
    assert git!(root, ["show", "#{run.branch}:fix.txt"]) == "landed"
    assert git!(root, ["show", "#{run.branch}:openspec/changes/c/tasks.md"]) =~ "- [x] 1.1"

    assert [%{data: answer}] = events(loop, "rule_answered")
    assert answer["rule"] == "base_merged_commit"
    assert answer["from"] == a
    assert answer["to"] == b
    assert answer["refusal"] =~ "the tree holds no fix.txt"
  end

  @tag scenario: "coding-loop/FR-1627/S2"
  test "a second refusal parks the run naming both refusals", %{dir: dir} do
    %{root: root, loop: loop, run: run, calls: calls} = run!(dir, "other.txt")
    assert_received {:moved, b}

    assert run.state == :waiting
    assert run.ask =~ "the repository's hook refused the task commit of 1.1"
    assert run.ask =~ "merged the moved base"
    assert length(String.split(run.ask, "the tree holds no fix.txt")) == 3
    assert calls(calls) == 2

    assert {:ok, _} = Git.run(root, ["merge-base", "--is-ancestor", b, run.ref])
    assert git!(root, ["show", "#{run.ref}:other.txt"]) == "landed"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "a"
    assert events(loop, "rule_answered") == []
  end

  @tag scenario: "coding-loop/FR-1627/S3"
  test "a refusal on an unmoved base parks as before", %{dir: dir} do
    %{root: root, loop: loop, run: run, a: a, calls: calls} = run!(dir, nil)

    assert run.state == :waiting
    assert run.ask =~ "the repository's hook refused the task commit of 1.1"
    assert run.ask =~ "subject: TEXT"
    refute run.ask =~ "merged the moved base"
    assert calls(calls) == 1
    assert git!(root, ["rev-parse", "main"]) == a
    assert git!(root, ["log", "--merges", "--format=%H", "#{a}..#{run.ref}"]) == ""
    assert events(loop, "rule_answered") == []
  end
end
