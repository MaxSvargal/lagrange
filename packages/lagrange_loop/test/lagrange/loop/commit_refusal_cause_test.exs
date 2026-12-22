# protects: coding-loop/FR-826 a refused runner commit is judged by its cause (a held git lock, a machine red, a named step, else the hook), and coding-loop/FR-827 a task commit records the tree it checked and the tree it committed
defmodule Lagrange.Loop.CommitRefusalCauseTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @lock_wait 30_000

  defp note(extra \\ %{}),
    do:
      Map.merge(
        %{
          "done" => "did it",
          "fragile" => "nothing",
          "next" => "next",
          "subject" => "Edit the module"
        },
        extra
      )

  defp root!(dir), do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

  # A `pre-commit` hook that prints `line` and exits 1 while the staged
  # `lib/a.ex` still reads `body`.
  defp hook!(root, dir, line, body) do
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "pre-commit")

    File.write!(hook, """
    #!/bin/sh
    if [ "$(git show :lib/a.ex 2>/dev/null)" = "#{body}" ]; then
      cat <<'EOF'
    #{line}
    EOF
      exit 1
    fi
    """)

    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    root
  end

  defp lock(dir), do: Path.join(git!(dir, ["rev-parse", "--absolute-git-dir"]), "index.lock")

  # The scripted check, leaving a held `index.lock` in the checked worktree.
  defp locking do
    fn dir, _gate, _base, _opts ->
      check = check(dir)
      File.write!(lock(dir), "")
      check
    end
  end

  # The runner's fake clock: each sleep is sent to the test, then `during` runs.
  defp waits(during \\ fn -> :ok end) do
    test = self()

    [
      sleep: fn ms ->
        send(test, {:slept, ms})
        during.()
      end
    ]
  end

  defp asks(loop), do: Enum.map(runs(loop), &(&1.ask || ""))

  defp inbox_holding(root, text) do
    root |> Lagrange.Loop.Inbox.items() |> Enum.filter(&(inspect(&1) =~ text))
  end

  @tag scenario: "coding-loop/FR-826/S1"
  test "a held index lock is a git lock and not the hook", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}],
        check: locking(),
        waits: waits()
      )

    assert_received {:slept, @lock_wait}
    refute_received {:slept, _}

    [run] = runs(loop)
    assert run.state == :waiting
    assert String.starts_with?(run.ask, "the machine failed the gate (git_lock)")
    assert run.ask =~ "index.lock"
    refute Enum.any?(asks(loop), &(&1 =~ "subject:"))

    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "a"
    assert subjects(root, run.branch) == []

    assert [%{data: data}] = Enum.filter(events(loop, "verdict"), & &1.data["commit_refused"])
    assert data["environment"] == "git_lock"
  end

  @tag scenario: "coding-loop/FR-826/S2"
  test "a lock that clears lets the second commit through", %{dir: dir} do
    root = root!(dir)
    test = self()

    check = fn d, gate, base, opts ->
      send(test, {:worktree, d})
      locking().(d, gate, base, opts)
    end

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}],
        check: check,
        waits:
          waits(fn ->
            assert_received {:worktree, d}
            File.rm!(lock(d))
          end)
      )

    assert_received {:slept, @lock_wait}
    assert [%{state: :converged}] = runs(loop)
    assert [_closed] = events(loop, "closed")
    assert events(loop, "verdict") == []
  end

  @step ~s({"name":"credo","status":"failed","owner":"agent","findings":[{"file":"lib/a.ex","line":3,"message":"m"}]})

  @tag scenario: "coding-loop/FR-826/S3"
  test "a hook red that names a step resumes the coder with its findings", %{dir: dir} do
    root = root!(dir) |> hook!(dir, @step, "a")
    test = self()

    open =
      fn r ->
        send(test, {:tasks, File.read!(Path.join(r.cwd, "openspec/changes/c/tasks.md"))})
      end

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, note: note()},
        %{write: %{"lib/a.ex" => "a2"}, note: note(), run: open}
      ])

    [_first, second] = ScriptedAgent.requests(script)
    assert second.prompt =~ "lib/a.ex:3"
    assert_received {:tasks, "## 1. Work\n\n- [ ] 1.1" <> _}
    assert inbox_holding(root, "subject:") == []

    [run] = runs(loop)
    assert run.state == :converged
    assert git!(root, ["show", "#{run.branch}:lib/a.ex"]) == "a2"
    assert git!(root, ["show", "#{run.branch}:openspec/changes/c/tasks.md"]) =~ "- [x] 1.1"

    # The refusal is a red of the turn, not a park: no verdict event ends it.
    assert events(loop, "verdict") == []
    assert [%{data: refused}] = events(loop, "commit_refused")
    assert refused["reason"] =~ "credo"
    assert [%{data: %{"first_pass" => false, "repairs" => 1}}] = events(loop, "closed")
  end

  @tag scenario: "coding-loop/FR-826/S3"
  test "a turn after a hook red that moves no line stalls as a red check's does", %{dir: dir} do
    root = root!(dir) |> hook!(dir, @step, "a")

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, note: note()},
        %{note: note()}
      ])

    assert [%{state: :stalled, ask: "the turn moved no line" <> _}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-826/S3"
  test "a hook red only a person clears parks for a person", %{dir: dir} do
    line = String.replace(@step, ~s("owner":"agent"), ~s("owner":"person"))
    root = root!(dir) |> hook!(dir, line, "a")

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    assert [%{state: :waiting, ask: ask}] = runs(loop)
    assert ask =~ "step credo is red and only a person can clear it: m"
    refute ask =~ "subject:"
    assert [%{data: data}] = Enum.filter(events(loop, "verdict"), & &1.data["commit_refused"])
    assert is_binary(data["checked_tree"]) and is_binary(data["commit_tree"])
  end

  @tag scenario: "coding-loop/FR-826/S4"
  test "a hook red of the machine parks as the machine", %{dir: dir} do
    line = ~s({"name":"lanes","status":"environment","kind":"disk","findings":[]})
    root = root!(dir) |> hook!(dir, line, "a")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    [run] = runs(loop)
    assert String.starts_with?(run.ask, "the machine failed the gate (disk)")
    refute run.ask =~ "subject:"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "a"
    assert [_one] = ScriptedAgent.requests(script)
  end

  @tag scenario: "coding-loop/FR-826/S4"
  test "a subject answer a hook step refuses resumes the coder", %{dir: dir} do
    root = root!(dir)
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "commit-msg")
    File.write!(hook, "#!/bin/sh\necho 'commit-msg: no'\nexit 1\n")
    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, note: note()},
        %{write: %{"lib/a.ex" => "a2"}, note: note()}
      ])

    [parked] = runs(loop)
    assert parked.ask =~ "subject: TEXT"
    File.rm!(hook)
    hook!(root, dir, @step, "a")

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(parked.id, 0, 8), "subject: Add the module",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    [_first, second] = ScriptedAgent.requests(script)
    assert second.prompt =~ "lib/a.ex:3"
    assert git!(root, ["show", "#{parked.branch}:lib/a.ex"]) == "a2"
  end

  @tag scenario: "coding-loop/FR-827/S1"
  test "a runner's tick is the one path the trees differ in", %{dir: dir} do
    root = root!(dir)

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    [run] = runs(loop)
    assert [%{data: closed}] = events(loop, "closed")
    assert closed["commit_tree"] == git!(root, ["rev-parse", "#{run.branch}^{tree}"])
    assert closed["checked_tree"] != closed["commit_tree"]
    assert closed["differs"] == ["openspec/changes/c/tasks.md"]
  end

  @tag scenario: "coding-loop/FR-827/S2"
  test "a turn that ticked its task commits the checked tree", %{dir: dir} do
    root = root!(dir)
    ticked = String.replace(tasks(["1.1 Edit `lib/a.ex`"]), "- [ ]", "- [x]")

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "a", "openspec/changes/c/tasks.md" => ticked},
          note: note()
        }
      ])

    assert [%{data: closed}] = events(loop, "closed")
    assert closed["checked_tree"] == closed["commit_tree"]
    refute Map.has_key?(closed, "differs")
  end

  @tag scenario: "coding-loop/FR-827/S1"
  test "a tree holds an edit of the same size and second as its index entry", %{dir: dir} do
    root = root!(dir)
    git!(root, ["config", "core.trustctime", "false"])
    file = Path.join(root, "lib/a.ex")
    second = System.os_time(:second) - 60

    File.write!(file, "aaa")
    File.touch!(file, second)
    git!(root, ["add", "-A"])
    File.touch!(Path.join(root, ".git/index"), second)
    File.write!(file, "bbb")
    File.touch!(file, second)

    tree = Lagrange.Loop.Worktree.snapshot_tree(root)
    assert git!(root, ["show", "#{tree}:lib/a.ex"]) == "bbb"
  end

  @tag scenario: "coding-loop/FR-827/S1"
  test "a refused commit's verdict carries both trees", %{dir: dir} do
    root = root!(dir) |> hook!(dir, "the hook says no", "a")

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    [run] = runs(loop)
    assert run.ask =~ "subject: TEXT"
    assert [%{data: data}] = Enum.filter(events(loop, "verdict"), & &1.data["commit_refused"])
    assert data["commit_tree"] == git!(root, ["rev-parse", "#{run.ref}^{tree}"])
    assert data["differs"] == ["openspec/changes/c/tasks.md"]
    assert data["checked_tree"] != data["commit_tree"]
  end

  @tag scenario: "coding-loop/FR-12243/S2"
  test "a hook in a slot with no dependencies parks as the machine", %{dir: dir} do
    line = "** (Mix) Can't continue due to errors on dependencies"
    root = root!(dir) |> hook!(dir, line, "a")

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    assert [%{ask: ask, kind: "harness"}] = runs(loop)
    assert ask =~ "a harness fault (harness)"
    assert ask =~ "retried 2 times; cause: slot"
    refute ask =~ "subject:"
    assert [_, _] = events(loop, "harness_retry")
    assert inbox_holding(root, "harness fault") == []
  end

  @no_verdict "  pre-commit  the gate on tree 42b407f863b5 exited 0 but recorded no green verdict " <>
                "(stopped by a signal?); the commit is refused (log x)"

  # A `pre-commit` hook that refuses with `line` its first `n` runs.
  defp refusing!(root, dir, n, line \\ @no_verdict) do
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "pre-commit")

    File.write!(hook, """
    #!/bin/sh
    count="$(dirname "$0")/runs"
    echo run >> "$count"
    if [ "$(wc -l < "$count")" -le #{n} ]; then
      cat >&2 <<'EOF'
    #{line}
    EOF
      exit 75
    fi
    """)

    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    root
  end

  @tag scenario: "coding-loop/FR-826/S4"
  test "a gate that exited 0 with no verdict commits on its one rerun", %{dir: dir} do
    root = root!(dir) |> refusing!(dir, 1)

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    assert [%{data: %{"environment" => "harness"}}] = events(loop, "harness_retry")
    assert subjects(root, hd(runs(loop)).branch) != []
  end

  @tag scenario: "coding-loop/FR-12243/S1"
  test "a slot fault at the commit is retried with no ask", %{dir: dir} do
    line = "** (Mix) Can't continue due to errors on dependencies"
    root = root!(dir) |> refusing!(dir, 2, line)

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    assert [%{data: %{"environment" => "slot", "try" => 1}}, %{data: %{"try" => 2}}] =
             events(loop, "harness_retry")

    assert events(loop, "parked") == []
    assert subjects(root, hd(runs(loop)).branch) != []
  end

  @tag scenario: "coding-loop/FR-826/S4"
  test "a gate with no verdict past its retries parks as a harness fault, never the change's red",
       %{
         dir: dir
       } do
    root = root!(dir) |> refusing!(dir, 3)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note()}])

    assert [%{ask: ask, kind: "harness"}] = runs(loop)
    assert ask =~ "a harness fault (harness)"
    assert ask =~ "recorded no green verdict"
    refute ask =~ "subject:"
  end
end
