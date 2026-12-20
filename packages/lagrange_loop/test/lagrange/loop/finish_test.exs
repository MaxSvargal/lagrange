# protects: coding-loop/FR-019 a reviewer on another model judges the finished change and its findings go back to a coder
# protects: coding-loop/FR-020 the runner archives a passed change and lands it, repairing a conflict or a failed finish command
# protects: verification/FR-1354 the landing records one task_landed event per task it lands on main
# protects: coding-loop/FR-032 a branch lands as one merge commit through a compare-and-swap of the base
# protects: coding-loop/FR-005 a blocked finish repair waits on a person and the answer resumes it
# protects: coding-loop/FR-026the runner removes the worktree and branch it made once the change lands
defmodule Lagrange.Loop.FinishTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Land, Runner}
  alias Lagrange.Loop.Store.TaskRun
  alias Lagrange.Loop.Stand.ScriptedAgent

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

  defp fixture(dir, opts \\ []) do
    n = Keyword.get(opts, :tasks, 1)
    lines = for i <- 1..n, do: "1.#{i} Edit `lib/c#{i}.ex` {tokens: 1000}"

    change =
      planned("status: approved\n" <> Keyword.get(opts, :meta, ""), %{
        tasks: tasks(lines),
        spec: @spec_text,
        radius: Keyword.get(opts, :radius, "coupled")
      })

    repo!(dir, %{"c" => change}, config: Keyword.get(opts, :config, @config))
  end

  defp edits(n), do: for(i <- 1..n, do: %{write: %{"lib/c#{i}.ex" => "ok #{i}"}})

  defp first_parents(root),
    do: root |> git!(["log", "--first-parent", "--format=%s", "main"]) |> String.split("\n")

  defp archived?(root),
    do: Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) != []

  test "coding-loop/FR-020/S1 a passed change is archived and lands as one merge commit, unpushed",
       %{dir: dir} do
    root = fixture(dir, tasks: 4, meta: "land: whole\n")

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], edits(4), review: [verdict("pass")])

    assert first_parents(root) == ["c", "fixture"]
    assert archived?(root)
    assert File.read!(Path.join(root, "openspec/specs/x/spec.md")) =~ @req

    assert git!(root, ["log", "--reverse", "--format=%s", "main^1..main^2"]) |> String.split("\n") ==
             for(i <- 1..4, do: "C 1.#{i}") ++ ["c: archive"]

    assert [%{data: %{"merge" => m, "tree" => tree, "pushed" => false}}] = events(loop, "landed")
    assert m == git!(root, ["rev-parse", "main"])
    assert tree == git!(root, ["rev-parse", "main^2^{tree}"])

    assert for(
             e <- Gatehouse.Events.read(root, with_test: true, kind: "task_landed"),
             do: {e["change"], e["task"], e["data"]["commit"]}
           )
           |> Enum.sort() == for(i <- 1..4, do: {"c", "1.#{i}", m})

    assert git!(root, ["status", "--porcelain"]) == ""
    refute git!(root, ["worktree", "list"]) =~ loop.worktree
    assert git!(root, ["branch", "--list", "loop/*"]) == ""
  end

  test "coding-loop/FR-019/S1 a blocking finding goes to a fresh coder, then a fresh reviewer judges again",
       %{dir: dir} do
    root = fixture(dir)

    finding = %{
      "file" => "lib/c1.ex",
      "line" => 1,
      "message" => "the level is dropped",
      "fix" => "keep the level"
    }

    review = ScriptedAgent.start([verdict("block", [finding]), verdict("pass")])

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], edits(1) ++ [%{write: %{"lib/c1.ex" => "kept"}}], review: review)

    [_task, repair] = ScriptedAgent.requests(script)
    assert repair.resume == nil
    assert repair.prompt =~ "lib/c1.ex:1 the level is dropped (fix: keep the level)"

    [first, second] = ScriptedAgent.requests(review)
    assert first.resume == nil and second.resume == nil
    assert first.session != second.session
    assert first.tools == "Read,Grep,Glob"
    assert first.model[:model] == "sonnet"
    assert Enum.map(events(loop, "reviewed"), & &1.data["verdict"]) == ["block", "pass"]
    assert File.read!(Path.join(root, "lib/c1.ex")) == "kept"
  end

  test "coding-loop/FR-019/S2 a reviewer's write is denied and recorded", %{dir: dir} do
    root = fixture(dir)
    review = [Map.put(verdict("pass"), :write, %{"lib/c1.ex" => "rewritten by the reviewer"})]

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], edits(1), review: review)

    assert [%{data: %{"tool" => "Write", "input" => %{"file_path" => "lib/c1.ex"}}}] =
             events(loop, "tool_denied")

    assert File.read!(Path.join(root, "lib/c1.ex")) == "ok 1"
  end

  test "coding-loop/FR-019/S3 one model for coder and reviewer refuses the start", %{dir: dir} do
    config =
      "[models: [coder: \"opus\", fallback: \"sonnet\", reviewer: [contained: \"opus\", coupled: \"sonnet\", critical: \"sonnet\"]]]"

    root = fixture(dir, config: config)

    {{:refused, [reason]}, script} = run_loop(root, ["c"], edits(1), review: [verdict("pass")])

    assert reason =~ "[models: [reviewer:]]"
    assert reason =~ "[models: [coder:]]"
    assert reason =~ "contained"
    assert ScriptedAgent.requests(script) == []
  end

  test "coding-loop/FR-019/S4 two unknown verdicts park the change and archive nothing",
       %{dir: dir} do
    root = fixture(dir)
    head = git!(root, ["rev-parse", "main"])
    review = ScriptedAgent.start([verdict("unknown"), verdict("unknown")])

    {{:ok, :waiting, _}, _} = run_loop(root, ["c"], edits(1), review: review)

    [first, second] = ScriptedAgent.requests(review)
    assert first.session != second.session
    assert git!(root, ["rev-parse", "main"]) == head
    refute archived?(root)
    assert [item] = Lagrange.Loop.Inbox.items(root)
    assert item.reason =~ "unknown"
  end

  test "coding-loop/FR-020/S2 a conflicting base goes to a repair coder, then lands", %{dir: dir} do
    root = fixture(dir)

    move_base = fn _request ->
      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\n  # base\nend\n")
      git!(root, ["commit", "-q", "-am", "base edit"])
    end

    steps = [
      %{
        write: %{"lib/c1.ex" => "ok", "lib/app.ex" => "defmodule App do\n  # c\nend\n"},
        run: move_base
      },
      %{write: %{"lib/app.ex" => "defmodule App do\n  # both\nend\n"}}
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps, review: [verdict("pass")])

    [_task, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "lib/app.ex"
    assert repair.prompt =~ "conflict"
    assert [%{data: %{"files" => ["lib/app.ex"]}}] = events(loop, "land_conflict")
    assert first_parents(root) == ["c", "base edit", "fixture"]
    assert File.read!(Path.join(root, "lib/app.ex")) =~ "# both"
  end

  @tag scenario: "coding-loop/FR-10172/S1"
  test "coding-loop/FR-020/S3 coding-loop/FR-10172/S1 a failing finish command runs after the landing",
       %{dir: dir} do
    config =
      "[models: [coder: \"opus\", fallback: \"sonnet\"], finish: [coupled: [\"echo mutants survived; exit 3\"]]]"

    root = fixture(dir, config: config)

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], edits(1), review: [verdict("pass")])

    assert [_task] = ScriptedAgent.requests(script)
    assert archived?(root)
    assert first_parents(root) == ["c", "fixture"]
    assert [landed] = events(loop, "landed")
    assert [%{data: %{"findings" => [finding]}} = extras] = events(loop, "finish_commands")
    assert finding =~ "mutants survived"
    assert extras.seq > landed.seq
  end

  @tag scenario: "coding-loop/FR-005/S3"
  test "coding-loop/FR-005/S3 a blocked finish repair waits on a person and takes the answer",
       %{dir: dir} do
    root = fixture(dir)
    finding = %{"file" => "lib/c1.ex", "line" => 1, "message" => "mutants survived"}

    blocked = %{
      "partial" => true,
      "done" => "nothing yet",
      "learned" => "nothing",
      "fragile" => "nothing",
      "next" => "kill the mutants",
      "blocked" => %{
        "kind" => "product_question",
        "text" => "the mutants need a decision",
        "evidence" => "lib/c1.ex:1"
      }
    }

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], edits(1) ++ [%{note: blocked}, %{write: %{"lib/fix.ex" => "ok"}}],
        review: [verdict("block", [finding]), verdict("pass")]
      )

    [_task, repair] = runs(loop)
    assert {repair.task, repair.state} == {"finish-1", :waiting}

    assert repair.ask ==
             "blocked: task finish-1: product_question: the mutants need a decision (evidence: lib/c1.ex:1)"

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(repair.id, 0, 8), "kill them",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _g, _b, _o -> check(d) end
             )

    [_, first, answer] = ScriptedAgent.requests(script)
    assert answer.resume == first.session
    assert answer.prompt =~ "kill them"
    assert Ash.get!(TaskRun, repair.id).state == :converged
    assert File.read!(Path.join(loop.worktree, "lib/fix.ex")) == "ok"
  end

  test "coding-loop/FR-032/S1 a base that moves before the swap is rebased on and graded again",
       %{dir: dir} do
    root = fixture(dir)
    test = self()
    moved = :counters.new(1, [])

    check = fn wt, gate, _base, _opts ->
      if gate == "prepush" and Path.wildcard(Path.join(wt, "openspec/changes/archive/*")) != [] do
        send(test, {:graded, git!(wt, ["rev-parse", "HEAD~1"])})

        if :counters.get(moved, 1) == 0 do
          :counters.add(moved, 1, 1)
          File.write!(Path.join(root, "lib/other.ex"), "other")
          git!(root, ["add", "-A"])
          git!(root, ["commit", "-q", "-m", "other landing"])
        end
      end

      check(wt)
    end

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], edits(1), review: [verdict("pass")], check: check)

    assert first_parents(root) == ["c", "other landing", "fixture"]
    assert_received {:graded, _}
    assert_received {:graded, _}
    assert git!(root, ["rev-parse", "main^1"]) == git!(root, ["rev-parse", ":/other landing"])
  end

  test "coding-loop/FR-032/S2 a red gate after the rebase leaves the base unchanged", %{dir: dir} do
    root = fixture(dir)
    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    File.write!(Path.join(wt, "lib/c1.ex"), "ok")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "c: task 1.1"])
    head = git!(root, ["rev-parse", "main"])
    finding = %{step: "format", file: "lib/c1.ex", line: 1, message: "red", fix: nil}

    assert {:error, :gate, [^finding]} =
             Land.land(root, wt, "loop/c/x", "main",
               subject: "c",
               grade: fn _ -> %{passed: false, findings: [finding]} end
             )

    assert git!(root, ["rev-parse", "main"]) == head
    assert git!(wt, ["branch", "--show-current"]) == "loop/c/x"
  end

  test "coding-loop/FR-032/S3 the base's checkout follows the landing with a clean status",
       %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], edits(1), review: [verdict("pass")])

    [%{data: %{"merge" => m}}] = events(loop, "landed")
    assert git!(root, ["rev-parse", "HEAD"]) == m
    assert git!(root, ["status", "--porcelain"]) == ""
    assert File.read!(Path.join(root, "lib/c1.ex")) == "ok 1"
  end
end
