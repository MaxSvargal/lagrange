# protects: coding-loop/FR-470 under a standing setting an agent resolves a base conflict, gated, once per base commit
defmodule Lagrange.Loop.StandingMergeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.{Loop, LoopMove}

  @setting "[standing: [base_moved: :merge]]"

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp root!(dir, config \\ @setting, radius \\ "coupled"),
    do:
      repo!(
        dir,
        %{
          "c" => %{
            tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n",
            radius: radius
          }
        },
        config: config,
        files: %{"lib/a.ex" => "a0\n", "openspec/specs/coding-loop/spec.md" => "s0\n"}
      )

  defp land!(root, files) do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
  end

  # The first task changes `path` on the branch while main lands its own line there.
  defp conflict(root, path \\ "lib/a.ex"),
    do: %{write: %{path => "loop\n"}, run: fn _ -> land!(root, %{path => "main\n"}) end}

  # A coder that resolves the merge in progress with `body` and commits it.
  defp merge(body) do
    %{
      run: fn r ->
        write!(r.cwd, "lib/a.ex", body)
        git!(r.cwd, ["add", "-A"])
        git!(r.cwd, ["commit", "-q", "--no-edit"])
      end
    }
  end

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp rows(stream),
    do: stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp parked(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp failed_merge(dir, body) do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [conflict(root), merge(body), %{write: %{"lib/b.ex" => "b"}}])

    {root, loop, script}
  end

  defp kept_ask!(root, loop, script) do
    assert length(ScriptedAgent.requests(script)) == 2
    run = parked(loop)
    assert run.task == "2.2"
    assert run.ask =~ "the base main moved and conflicts with branch #{branch(loop)} in: lib/a.ex"
    assert run.ask =~ "; merge by standing setting failed: "

    wt = worktree(loop)
    assert Git.run!(wt, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", branch(loop)])
    assert subjects(root, branch(loop)) == ["C 2.1"]
    assert Git.commit(wt, "MERGE_HEAD") == nil
    assert Git.changed(wt) == []
    run
  end

  @tag scenario: "coding-loop/FR-470/S1"
  test "an agent resolves a conflict and the task goes on", %{dir: dir, stream: stream} do
    root = root!(dir)
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        conflict(root),
        merge("merged\n"),
        %{
          run: fn r -> send(test, {:task_tree, File.read!(Path.join(r.cwd, "lib/a.ex"))}) end,
          write: %{"lib/b.ex" => "b"}
        }
      ])

    [_, merge_turn, _] = ScriptedAgent.requests(script)
    assert merge_turn.prompt =~ "left its merge in progress with conflicts in lib/a.ex"
    assert_received {:task_tree, "merged\n"}

    merge = git!(root, ["rev-list", "--merges", "-1", branch(loop)])
    assert git!(root, ["merge-base", "--is-ancestor", "main", branch(loop)]) == ""
    tree = git!(root, ["rev-parse", merge <> "^{tree}"])
    assert_received {:check, _, _, ^tree}

    # The pin moves to the merged base too, in a `base_merged` row of its own.
    assert [%{data: merged}] =
             Enum.filter(events(loop, "base_merged"), &(&1.data["resolved_by"] == "agent"))

    assert merged["to"] == merge

    assert [row] = Enum.filter(rows(stream), &(&1["row"] == "standing_decided"))
    assert row["setting"] == "base_moved"
    assert row["paths"] == ["lib/a.ex"]
    assert row["merge"] == merge

    refute Enum.any?(runs(loop), &(&1.state == :waiting))
    refute Enum.any?(rows(stream), &(&1["row"] == "ask"))
  end

  @tag scenario: "coding-loop/FR-470/S2"
  test "a red gate after the merge keeps the ask", %{dir: dir} do
    {root, loop, script} = failed_merge(dir, "RED\n")
    run = kept_ask!(root, loop, script)
    assert run.ask =~ "the commit gate failed on the merged tree: lib/a.ex: RED marker"
  end

  @tag scenario: "coding-loop/FR-470/S3"
  test "a marker left keeps the ask", %{dir: dir} do
    {root, loop, script} =
      failed_merge(dir, "<<<<<<< HEAD\nloop\n=======\nmain\n>>>>>>> main\n")

    run = kept_ask!(root, loop, script)
    assert run.ask =~ "a conflict marker is left in lib/a.ex"
  end

  @tag scenario: "coding-loop/FR-470/S4"
  test "one attempt per base commit", %{dir: dir} do
    {root, loop, script} = failed_merge(dir, "RED\n")
    first = kept_ask!(root, loop, script)
    [_, failed] = String.split(first.ask, "; merge by standing setting failed: ")
    Ash.update!(first, %{}, action: :resume)
    LoopMove.finish(Ash.get!(Loop, loop.id), :stopped)

    {{:ok, :waiting, again}, script} =
      run_loop(root, ["c"], [merge("merged\n"), %{write: %{"lib/b.ex" => "b"}}],
        from: String.slice(loop.id, 0, 8)
      )

    assert ScriptedAgent.requests(script) == []
    run = parked(again)
    assert run.task == "2.2"
    assert run.ask =~ "conflicts with branch #{branch(again)} in: lib/a.ex"
    assert String.ends_with?(run.ask, "; merge by standing setting failed: " <> failed)
    Ash.update!(run, %{}, action: :resume)
    LoopMove.finish(Ash.get!(Loop, again.id), :stopped)

    land!(root, %{"lib/a.ex" => "main again\n"})

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [merge("merged\n"), %{write: %{"lib/b.ex" => "b"}}],
        from: String.slice(again.id, 0, 8)
      )

    assert length(ScriptedAgent.requests(script)) == 2
  end

  @tag scenario: "coding-loop/FR-470/S5"
  test "a reserved path or radius keeps the ask", %{dir: dir} do
    spec = "openspec/specs/coding-loop/spec.md"
    reserved = root!(Path.join(dir, "path"))
    critical = root!(Path.join(dir, "radius"), @setting, "critical")

    for {root, path} <- [{reserved, spec}, {critical, "lib/a.ex"}] do
      {{:ok, :waiting, loop}, script} =
        run_loop(root, ["c"], [conflict(root, path), merge("merged\n")])

      assert length(ScriptedAgent.requests(script)) == 1
      run = parked(loop)
      assert run.task == "2.2"
      assert run.ask =~ "conflicts with branch #{branch(loop)} in: #{path}"
      refute run.ask =~ "merge by standing setting"
      assert events(loop, "standing_merge") == []
    end
  end
end
