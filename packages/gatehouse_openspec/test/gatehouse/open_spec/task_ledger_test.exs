defmodule Gatehouse.OpenSpec.TaskLedgerTest do
  @moduledoc "A change's task list keeps its tasks against the base (`verification/FR-1004`)."
  # protects: an agent's diff that drops, rewrites or ticks a task without its evidence is refused, unless an SCR accepted before the diff covers the rewrite
  # protects: verification/FR-1074
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.TaskLedger

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @tasks "openspec/changes/grade/tasks.md"

  @base """
  ## 2. Diff checks

  - [x] 2.1 Add the test integrity rule.
    Caught-by: `test/a_test.exs`.
  - [ ] 2.2 Add the read-only step.
  - [ ] 2.3 Add the task ledger.
  """

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp commit!(dir) do
    git!(dir, ["add", "-A"])
    git!(dir, @author ++ ["commit", "-q", "--allow-empty", "-m", "c"])
  end

  # A repository whose `main` holds the change's task list, on a work branch.
  defp work!(dir, files \\ %{@tasks => @base}) do
    git!(dir, ["init", "-q", "-b", "main"])
    for {rel, body} <- files, do: put!(dir, rel, body)
    commit!(dir)
    git!(dir, ["checkout", "-q", "-b", "work"])
    dir
  end

  defp run(dir, opts),
    do: TaskLedger.run(dir, Keyword.merge([base: "main", openspec_root: "openspec"], opts))

  @tag scenario: "verification/FR-1004/S1"
  test "a deleted task blocks an agent and names the change and the task", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @tasks, String.replace(@base, "- [ ] 2.3 Add the task ledger.\n", ""))

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "grade"
    assert message =~ "task 2.3"
    assert message =~ "main"
  end

  describe "the count of ticked tasks without a fault record" do
    @ceiling "docs/unrecorded.ceiling"
    @recorded """
    - [x] 1.1 Guard
      Fault-injection: lib/guard.ex -- dropped it
    - [x] 1.2 Reword {no-behavior: docs only}
    - [ ] 1.3 Open
    """

    defp counted(dir, file \\ @ceiling),
      do: run(dir, actor: :agent, tick_requires: [], unrecorded_ceiling: file)

    defp with_archive!(dir, limit) do
      work!(dir, %{
        @tasks => @recorded,
        @ceiling => "#{limit}\n",
        "openspec/changes/archive/2026-01-01-old/tasks.md" => "- [x] 3.1 Old\n- [x] 3.2 Older\n"
      })
    end

    @tag scenario: "verification/FR-12284/S2"
    test "over the number in the file it blocks, naming the count, the number and the diff's own task first",
         %{tmp_dir: dir} do
      with_archive!(dir, 2)
      assert counted(dir) == :ok

      put!(dir, @tasks, @recorded <> "- [x] 1.4 Bare\n")

      assert {:error, message} = counted(dir)
      assert message =~ "3 ticked tasks"
      assert message =~ "ceiling 2 in #{@ceiling}"
      assert message =~ "first: #{@tasks} task 1.4, openspec/changes/archive/"
    end

    @tag scenario: "verification/FR-12284/S2"
    test "a missing file reads 0", %{tmp_dir: dir} do
      with_archive!(dir, 2)
      File.rm!(Path.join(dir, @ceiling))

      assert {:error, message} = counted(dir)
      assert message =~ "2 ticked tasks"
      assert message =~ "ceiling 0"
    end

    @tag scenario: "verification/FR-12284/S3"
    test "with no file set nothing is counted", %{tmp_dir: dir} do
      with_archive!(dir, 0)
      assert counted(dir, nil) == :ok
    end
  end

  test "the same diff from a person is reported and ends warned", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @tasks, String.replace(@base, "- [ ] 2.3 Add the task ledger.\n", ""))

    assert {:warned, message} = run(dir, actor: :person, tick_requires: [])

    assert message =~ "task 2.3"
  end

  test "a task whose text changed blocks an agent", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @tasks, String.replace(@base, "Add the task ledger.", "Skip the task ledger."))

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.3"
    assert message =~ "text"
  end

  test "a task turned from open to in progress reads as lost", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @tasks, String.replace(@base, "- [ ] 2.3", "- [~] 2.3"))

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "lost task 2.3"
  end

  test "an in-progress line ends the notes of the task above it" do
    body = "- [x] 2.1 Add the rule\n  note one\n- [~] 2.2 Add the step\n  note two\n"

    assert TaskLedger.tasks(body) == [
             %{key: "2.1", text: "2.1 Add the rule", ticked?: true, notes: ["note one"]}
           ]
  end

  @tag scenario: "verification/FR-1004/S2"
  test "a tick without a required line blocks and names the task and the line", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, "lib/a.ex", "")

    put!(
      dir,
      @tasks,
      String.replace(
        @base,
        "- [ ] 2.2 Add the read-only step.\n",
        "- [x] 2.2 Add the read-only step.\n  Fault-injection: lib/a.ex -- the globs read once.\n"
      )
    )

    assert {:error, message} =
             run(dir, actor: :agent, tick_requires: ["Fault-injection:", "Caught-by:"])

    assert message =~ "task 2.2"
    assert message =~ "Caught-by:"
    refute message =~ "Fault-injection:"
  end

  test "a tick with every required line, and notes added under a task, pass", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, "lib/a.ex", "")
    put!(dir, "test/a_test.exs", "")

    put!(
      dir,
      @tasks,
      @base
      |> String.replace(
        "- [ ] 2.2 Add the read-only step.\n",
        "- [x] 2.2 Add the read-only step.\n  Fault-injection: lib/a.ex -- read once.\n  Caught-by: test/a_test.exs:3 -- \"reads once\"\n"
      )
      |> String.replace("2.3 Add the task ledger.\n", "2.3 Add the task ledger.\n  A note.\n")
    )

    assert run(dir, actor: :agent, tick_requires: ["Fault-injection:", "Caught-by:"]) == :ok
  end

  test "a tick the base already holds is not judged again", %{tmp_dir: dir} do
    work!(dir, %{@tasks => String.replace(@base, "  Caught-by: `test/a_test.exs`.\n", "")})
    put!(dir, @tasks, String.replace(@base, "  Caught-by: `test/a_test.exs`.\n", "") <> "\n")

    assert run(dir, actor: :agent, tick_requires: ["Caught-by:"]) == :ok
  end

  test "a new change's ticked task needs its lines too", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, "openspec/changes/fresh/tasks.md", "- [x] 1.1 Do it.\n")

    assert {:error, message} = run(dir, actor: :agent, tick_requires: ["Caught-by:"])
    assert message =~ "fresh"
    assert message =~ "task 1.1"
  end

  test "an archived change keeps its tasks under its new path", %{tmp_dir: dir} do
    work!(dir)
    File.rm!(Path.join(dir, @tasks))
    put!(dir, "openspec/changes/archive/2026-11-05-grade/tasks.md", @base)

    assert run(dir, actor: :agent, tick_requires: []) == :ok
  end

  test "a deleted change loses every task", %{tmp_dir: dir} do
    work!(dir)
    File.rm!(Path.join(dir, @tasks))

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.1"
    assert message =~ "task 2.3"
  end

  test "a task list outside the OpenSpec root is not read", %{tmp_dir: dir} do
    work!(dir, %{"notes/changes/x/tasks.md" => @base})
    put!(dir, "notes/changes/x/tasks.md", "")

    assert run(dir, actor: :agent, tick_requires: []) == :ok
  end

  @scr "openspec/changes/grade/scr/001-rewrite.md"
  @rewritten String.replace(@base, "Add the task ledger.", "Add the task ledger by its SCR.")

  defp scr(decision, covers \\ "2.3") do
    """
    # SCR-001: task #{covers} names the wrong step

    Recommended: accept the proposed text.
    #{decision}
    Covers: #{@tasks}##{covers}
    """
  end

  @tag scenario: "verification/FR-1135/S1"
  test "a person's diff applying an accepted SCR passes", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @scr, scr("Decision: accepted as proposed"))
    put!(dir, @tasks, @rewritten)

    assert run(dir, actor: :person, tick_requires: []) == :ok
  end

  @tag scenario: "verification/FR-1135/S2"
  test "an agent applies an SCR the base holds accepted", %{tmp_dir: dir} do
    work!(dir, %{@tasks => @base, @scr => scr("Decision: accepted as proposed")})
    put!(dir, @tasks, @rewritten)

    assert run(dir, actor: :agent, tick_requires: []) == :ok
  end

  @tag scenario: "verification/FR-1135/S3"
  test "an agent cannot accept its own SCR", %{tmp_dir: dir} do
    work!(dir)
    put!(dir, @scr, scr("Status: decided\nDecision: accepted as proposed"))
    put!(dir, @tasks, @rewritten)

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.3"
  end

  @tag scenario: "verification/FR-1135/S4"
  test "an open SCR, or one covering another task, sanctions nothing", %{tmp_dir: dir} do
    work!(dir, %{
      @tasks => @base,
      @scr => scr(""),
      "openspec/changes/grade/scr/002-other.md" => scr("Decision: accepted", "2.2")
    })

    put!(dir, @tasks, @rewritten)

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.3"
    assert {:warned, warned} = run(dir, actor: :person, tick_requires: [])
    assert warned =~ "task 2.3"
  end

  @tag scenario: "verification/FR-1135/S5"
  test "a rejected SCR does not sanction", %{tmp_dir: dir} do
    work!(dir, %{@tasks => @base, @scr => scr("Decision: rejected, 2026-11-06")})
    put!(dir, @tasks, @rewritten)

    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.3"
  end

  @tag scenario: "verification/FR-1003/S5"
  test "on the base branch the read-only, task-ledger and test-integrity steps end skipped",
       %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "develop"])
    put!(dir, ".gatehouse.exs", "[readonly: [\".gatehouse.exs\"]]\n")
    put!(dir, @tasks, @base)
    put!(dir, "test/a_test.exs", "assert true\n")
    commit!(dir)

    put!(dir, ".gatehouse.exs", "[readonly: []]\n")
    put!(dir, @tasks, "")
    put!(dir, "test/a_test.exs", "")
    git!(dir, ["add", "-A"])

    outcomes = [
      Gatehouse.Readonly.run(dir, base: "develop", actor: :agent, globs: [".gatehouse.exs"]),
      run(dir, base: "develop", actor: :agent, tick_requires: []),
      Gatehouse.SourceRules.TestIntegrity.run(dir, base: "develop", actor: :agent, config: [])
    ]

    for outcome <- outcomes do
      assert {:skipped, reason} = outcome
      assert reason =~ "the branch is the base develop"
    end
  end

  @tag subject: "Gatehouse.OpenSpec.TaskLedger/a-merge-taking-the-other-parents-tasks-as-is"
  test "a merge that takes the other parent's task list as is rewrites nothing", %{tmp_dir: dir} do
    work!(dir)
    git!(dir, ["checkout", "-q", "-b", "other", "main"])
    put!(dir, @tasks, String.replace(@base, "2.3 Add the task ledger.", "2.3 Add the ledger."))
    commit!(dir)
    git!(dir, ["checkout", "-q", "work"])
    put!(dir, "lib/a.ex", "a")
    commit!(dir)
    git!(dir, @author ++ ["merge", "-q", "--no-commit", "--no-ff", "other"])

    assert run(dir, actor: :agent, tick_requires: []) == :ok

    commit!(dir)
    put!(dir, "lib/b.ex", "b")
    commit!(dir)
    assert run(dir, actor: :agent, tick_requires: []) == :ok

    put!(dir, @tasks, String.replace(@base, "2.3 Add the task ledger.", "2.3 Add a ledger."))
    assert {:error, message} = run(dir, actor: :agent, tick_requires: [])
    assert message =~ "task 2.3"
  end
end

defmodule Gatehouse.OpenSpec.TaskLedgerNotesTest do
  # protects: verification/FR-1074
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.TaskLedger

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @requires ["Fault-injection:", "Caught-by:"]

  setup %{tmp_dir: root} do
    for path <- ["lib/guard.ex", "test/guard_test.exs"] do
      File.mkdir_p!(Path.join(root, Path.dirname(path)))
      File.write!(Path.join(root, path), "")
    end

    :ok
  end

  defp unnoted(body, root), do: TaskLedger.unnoted(body, @requires, root)

  @tag scenario: "verification/FR-1074/S1"
  test "a note with no path names the task and the note", %{tmp_dir: root} do
    body =
      "- [x] 1.1 Guard\n  Fault-injection: dropped the guard\n  Caught-by: test/guard_test.exs:4 -- \"guards\"\n"

    assert [message] = unnoted(body, root)
    assert message =~ "task 1.1"
    assert message =~ ~s("Fault-injection: dropped the guard")
  end

  test "a note whose path is not in the working tree is refused; one whose path is passes", %{
    tmp_dir: root
  } do
    shaped =
      "- [x] 1.1 Guard\n  Fault-injection: lib/guard.ex -- dropped it\n  Caught-by: `test/guard_test.exs`:4 -- \"guards\"\n"

    assert unnoted(shaped, root) == []

    assert [message] = unnoted(String.replace(shaped, "lib/guard.ex", "lib/gone.ex"), root)
    assert message =~ "Fault-injection:"
  end

  @tag scenario: "verification/FR-1074/S2"
  test "an opt-out with a reason needs no notes", %{tmp_dir: root} do
    assert unnoted("- [x] 2.1 Reword the guide {no-behavior: docs only}\n", root) == []
  end

  @tag scenario: "verification/FR-1074/S3"
  test "an opt-out with no reason names the task", %{tmp_dir: root} do
    assert [message] = unnoted("- [x] 2.1 Reword the guide {no-behavior: }\n", root)
    assert message =~ "task 2.1"
  end

  test "an opt-out that does not close on its line is refused", %{tmp_dir: root} do
    assert [message] = unnoted("- [x] 2.1 Reword the guide {no-behavior: docs\n  only}\n", root)
    assert message =~ "does not close on its line"
  end

  @tag scenario: "verification/FR-12284/S1"
  test "a word of `no_behavior:` opens the marker, and only where the product names it", %{
    tmp_dir: root
  } do
    body = "- [x] 2.1 Reword the guide {sans effet: docs only}\n"

    settings = fn words ->
      File.write!(
        Path.join(root, ".gatehouse.exs"),
        inspect(extensions: [Gatehouse.OpenSpec], openspec: [no_behavior: words])
      )

      File.touch!(Path.join(root, ".gatehouse.exs"), 1_000_000 + length(words))
    end

    Gatehouse.Config.with_scoped(:root, root, fn ->
      settings.([])
      assert [_, _] = unnoted(body, root)

      settings.(["sans effet"])
      assert unnoted(body, root) == []
      assert unnoted("- [x] 2.1 Reword the guide {no-behavior: docs only}\n", root) == []
      assert [message] = unnoted("- [x] 2.1 Reword the guide {sans effet: }\n", root)
      assert message =~ "task 2.1"
    end)
  end

  test "with no required lines nothing is judged", %{tmp_dir: root} do
    assert TaskLedger.unnoted("- [x] 2.1 Guard {no-behavior: }\n", [], root) == []
  end

  test "the step is load-steady: its red fails without the overload wait" do
    assert Gatehouse.Step.load(TaskLedger.step()) == :steady
  end
end
