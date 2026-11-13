# protects: coding-loop/FR-364 a base-conflict ask a tool resolves is answered by a gated rule merge, any other stays
defmodule Lagrange.Loop.BaseConflictRuleTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{AskStream, Git, Inbox}

  @union "docs/measurements.md merge=union\nCHANGELOG.md merge=union\n"

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp root!(dir, tasks \\ ["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"]),
    do:
      repo!(
        dir,
        %{"c" => %{tasks: "## 2. Work\n\n" <> Enum.map_join(tasks, "", &"- [ ] #{&1}\n")}},
        files: %{
          "docs/measurements.md" => "m0\n",
          "CHANGELOG.md" => "c0\n",
          "mix.lock" => "v1\n",
          "lib/lagrange/loop/runner.ex" => "r0\n"
        }
      )

  defp land!(root, files) do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp rows(stream),
    do: stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp parked(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  # The first task edits the two append-only files on the branch; main lands
  # the union attribute with its own lines in them, so the plain merge before
  # the next task conflicts on both.
  defp append_conflict(root, main_line) do
    %{
      write: %{
        "lib/a.ex" => "a",
        "docs/measurements.md" => "m0\nloop\n",
        "CHANGELOG.md" => "c0\nloop\n"
      },
      run: fn _ ->
        land!(root, %{
          ".gitattributes" => @union,
          "docs/measurements.md" => "m0\nmain\n",
          "CHANGELOG.md" => "c0\n#{main_line}\n"
        })
      end
    }
  end

  @tag scenario: "coding-loop/FR-364/S1"
  test "append-only paths are merged by their union driver and the run is answered",
       %{dir: dir, stream: stream} do
    root = root!(dir)
    test = self()

    steps = [
      append_conflict(root, "main"),
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r -> send(test, {:tree, File.read!(Path.join(r.cwd, "CHANGELOG.md"))}) end
      }
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert length(ScriptedAgent.requests(script)) == 2
    assert_received {:tree, changelog}
    assert changelog =~ "loop"
    assert changelog =~ "main"

    assert [answer] = events(loop, "rule_answered")
    assert answer.data["rule"] == "union"
    assert Enum.sort(answer.data["paths"]) == ["CHANGELOG.md", "docs/measurements.md"]
    merge = answer.data["merge"]
    assert {:ok, _} = Git.run(root, ["merge-base", "--is-ancestor", merge, branch(loop)])
    assert git!(root, ["rev-parse", merge <> "^2"]) == git!(root, ["rev-parse", "main"])

    run = Enum.find(runs(loop), &(&1.task == "2.2"))
    assert run.state == :converged
    assert [answered] = Enum.filter(events(loop, "answered"), &(&1.task_run_id == run.id))
    assert answered.data["answered_by"] == "rule:union"
    assert answered.data["answer"] =~ merge

    rows = rows(stream)
    assert [audit] = Enum.filter(rows, &(&1["row"] == "rule_answer"))
    assert audit["run"] == run.id
    assert audit["answered_by"] == "rule:union"
    assert audit["merge"] == merge
    assert Enum.sort(audit["paths"]) == ["CHANGELOG.md", "docs/measurements.md"]
    refute Enum.any?(AskStream.open(stream), &(&1["run"] == run.id))
    assert Inbox.waiting(root) == []
  end

  @tag scenario: "coding-loop/FR-364/S2"
  test "a lock the base moved and the branch did not is taken from the base, deps refetched",
       %{dir: dir} do
    root = root!(dir, ["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`", "2.3 Edit `lib/d.ex`"])
    fixture = git!(root, ["rev-parse", "HEAD"])
    test = self()

    steps = [
      # Main moves the pin; the branch takes it by the clean merge before 2.2.
      %{write: %{"lib/a.ex" => "a"}, run: fn _ -> land!(root, %{"mix.lock" => "v2\n"}) end},
      # Main is rewritten to another pin, so the next merge conflicts in the lock alone.
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn _ ->
          git!(root, ["reset", "-q", "--hard", fixture])
          land!(root, %{"mix.lock" => "v3\n"})
        end
      },
      %{
        write: %{"lib/d.ex" => "d"},
        run: fn r -> send(test, {:lock, File.read!(Path.join(r.cwd, "mix.lock"))}) end
      }
    ]

    refetch = fn tmp ->
      send(test, {:refetched, File.read!(Path.join(tmp, "mix.lock"))})
      :ok
    end

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], steps, refetch: refetch)

    assert [_] = events(loop, "base_merged")
    assert [%{data: %{"paths" => ["mix.lock"]}}] = events(loop, "base_conflict")
    assert_received {:refetched, "v3\n"}
    assert_received {:lock, "v3\n"}
    assert [%{data: %{"rule" => "lock", "paths" => ["mix.lock"]}}] = events(loop, "rule_answered")
    assert Enum.find(runs(loop), &(&1.task == "2.3")).state == :converged
  end

  @tag scenario: "coding-loop/FR-364/S3"
  test "a code path no rule covers leaves the ask, naming it", %{dir: dir, stream: stream} do
    root = root!(dir)

    steps = [
      %{
        write: %{
          "lib/a.ex" => "a",
          "lib/lagrange/loop/runner.ex" => "r0\nloop\n",
          "docs/measurements.md" => "m0\nloop\n"
        },
        run: fn _ ->
          land!(root, %{
            ".gitattributes" => @union,
            "lib/lagrange/loop/runner.ex" => "r0\nmain\n",
            "docs/measurements.md" => "m0\nmain\n"
          })
        end
      },
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "rule_answered") == []
    run = parked(loop)
    assert run.task == "2.2"
    assert run.ask =~ "no rule covers lib/lagrange/loop/runner.ex"
    refute run.ask =~ "no rule covers docs/measurements.md"
    assert [entry] = Inbox.entries(root, [])
    assert entry.reason =~ "no rule covers lib/lagrange/loop/runner.ex"
    assert Enum.any?(AskStream.open(stream), &(&1["run"] == run.id))

    assert Git.run!(worktree(loop), ["rev-parse", "HEAD"]) ==
             git!(root, ["rev-parse", branch(loop)])
  end

  @tag scenario: "coding-loop/FR-364/S4"
  test "a rule merge the gate fails leaves the ask with the attempt and the branch unchanged",
       %{dir: dir, stream: stream} do
    root = root!(dir)
    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [append_conflict(root, "RED")])

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "rule_answered") == []
    run = parked(loop)
    assert run.task == "2.2"
    assert run.ask =~ "rule union merged the base at"
    assert run.ask =~ "the gate failed in format"
    assert run.ask =~ "the branch is unchanged"
    assert Enum.any?(AskStream.open(stream), &(&1["run"] == run.id))
    refute Enum.any?(rows(stream), &(&1["row"] == "rule_answer"))

    assert subjects(root, branch(loop)) == ["Edit `lib/a.ex`"]
    assert git!(root, ["rev-list", "--merges", "main.." <> branch(loop)]) == ""
    wt = worktree(loop)
    assert Git.run!(wt, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", branch(loop)])
    assert Git.changed(wt) == []

    assert Git.run!(wt, ["worktree", "list", "--porcelain"])
           |> String.split("worktree ")
           |> length() == 3
  end
end
