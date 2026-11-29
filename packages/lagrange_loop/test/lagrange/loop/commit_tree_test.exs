# protects: coding-loop/FR-1601 the runner's gate judges the tree its task or stable-part commit records, so the commit hook passes it on the gate's verdict, and a turn that does not close keeps its task open
defmodule Lagrange.Loop.CommitTreeTest do
  use Lagrange.Loop.Case, async: true

  @tasks "openspec/changes/c/tasks.md"

  # A pre-commit hook that passes only a staged tree whose last precommit
  # verdict in the shared record is green, by the hook's own reader.
  defp hook!(root, dir) do
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "pre-commit")
    green = Application.app_dir(:gatehouse, "priv/githooks/verdict-green.exs")

    File.write!(hook, """
    #!/bin/sh
    tree=$(git write-tree)
    record="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse/verdicts.jsonl"
    if "#{System.find_executable("elixir")}" "#{green}" "$record" "$tree" >/dev/null 2>&1; then
      echo "$tree" >> "#{dir}/passed"
      exit 0
    fi
    echo "pre-commit: no green verdict on tree $tree" >&2
    exit 1
    """)

    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    root
  end

  # The scripted check, recording a green verdict on its tree as a routed
  # green does (coding-loop/FR-723) and reporting each gated tree.
  defp recording(test, env \\ nil) do
    fn dir, _gate, _base, _opts ->
      check = check(dir)
      tasks = File.read(Path.join(dir, @tasks))
      send(test, {:gated, check.tree, tasks, File.read(Path.join(dir, "lib/a.ex"))})

      cond do
        env ->
          %{check | passed: false, findings: [], failing: []}
          |> Map.merge(%{environment: env, fix: "free the disk"})

        check.passed ->
          Gatehouse.Verdicts.record(dir, %{
            tree: check.tree,
            gate: "precommit",
            status: "ok",
            seat: "check-178"
          })

          check

        true ->
          check
      end
    end
  end

  defp note(subject),
    do: %{"done" => "did it", "fragile" => "nothing", "next" => "next", "subject" => subject}

  # The gated trees and their tasks.md, oldest first; with `edit`, only the
  # gates that saw the turn's `lib/a.ex` (the task's start check gates the
  # tree before the turn).
  defp gated(edit \\ nil) do
    receive do
      {:gated, tree, tasks, a} ->
        rest = gated(edit)
        if edit == nil or a == {:ok, edit}, do: [{tree, tasks} | rest], else: rest
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-1601/S1"
  test "a closing turn's gate judges the tree its task commit records", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    hook!(root, dir)

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note("Edit the module")}],
        check: recording(self())
      )

    [run] = runs(loop)
    assert subjects(root, run.branch) == ["Edit the module"]
    committed = git!(root, ["rev-parse", "#{run.branch}^{tree}"])

    assert [{^committed, {:ok, tasks}} | _later] = gated("a")
    assert tasks =~ "- [x] 1.1"
    assert File.read!(Path.join(dir, "passed")) == committed <> "\n"
  end

  @tag scenario: "coding-loop/FR-1601/S2"
  test "a closing turn whose gate ends environment keeps the task open", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note("Edit the module")}],
        check: recording(self(), :disk)
      )

    [run] = runs(loop)
    assert run.state == :waiting
    assert [{_tree, {:ok, gated}}] = gated("a")
    assert gated =~ "- [x] 1.1"

    assert git!(root, ["show", "#{run.ref}:#{@tasks}"]) =~ "- [ ] 1.1"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "a"
    assert File.read!(Path.join(worktree(loop), @tasks)) =~ "- [ ] 1.1"
  end

  @tag scenario: "coding-loop/FR-1601/S3"
  test "a stable part's gate judges the tree its commit records", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    partial = %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest",
      "stable_files" => ["lib/stock/lot.ex"],
      "rest_tokens" => 300_000
    }

    {{:ok, :waiting, loop}, _script} =
      run_loop(
        root,
        ["c"],
        [
          %{
            write: %{"lib/r1.ex" => "RED", "lib/stock/lot.ex" => "lot"},
            calls: [100_000, 180_000, 181_000],
            soft_note: partial
          }
        ],
        check: recording(self())
      )

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"

    [sha] =
      for line <- String.split(git!(root, ["log", "--format=%H %s", "main..#{branch}"]), "\n"),
          [sha, subject] = String.split(line, " ", parts: 2),
          subject == "c: task 1.1.1, a stable part of 1.1",
          do: sha

    committed = git!(root, ["rev-parse", "#{sha}^{tree}"])

    assert {_tree, {:ok, tasks}} = Enum.find(gated(), fn {tree, _} -> tree == committed end)
    assert tasks =~ "  - [x] 1.1.1 Stable part: `lib/stock/lot.ex`"
  end
end
