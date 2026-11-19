defmodule Gatehouse.OpenSpec.TaskCommitTest do
  # protects: a lane's task commit carries the runner's message shape and is refused on a foreign trailer or an open task (coding-loop/FR-145)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.TaskCommit

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "add-a-profile-reader"
  @tasks "openspec/changes/#{@change}/tasks.md"
  @coauthor "Co-Authored-By: M <m@example.com>"

  defp tasks(box),
    do: """
    ## 2. Profiles

    - [#{box}] 2.1 Add the profile reader in lagrange_loop
      Verify: the reader test passes.
    - [ ] 2.2 Add the profile writer
    """

  # A fixture repository whose base commit holds the change with 2.1 open,
  # then a staged source file and a staged tasks.md with 2.1 in `box`.
  defp fixture(root, box, base_files \\ %{}) do
    config(root, [])
    change(root, @change, %{"tasks.md" => tasks(" ")})
    for {path, body} <- base_files, do: put(root, path, body)
    git_init(root)
    commit(root, "Base")
    put(root, "lib/profile.ex", "defmodule Profile do\nend\n")
    put(root, @tasks, tasks(box))
    git(root, ["add", "lib/profile.ex", @tasks])
  end

  defp task_commit(root, argv) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.task_commit", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("..", __DIR__),
      env: [{"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}, {"GATEHOUSE_BASE", nil}],
      stderr_to_stdout: true
    )
  end

  defp head(root) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)
    String.trim(out)
  end

  defp body(root) do
    {out, 0} = System.cmd("git", ~w(log -1 --format=%B), cd: root)
    out
  end

  @tag scenario: "coding-loop/FR-145/S1"
  test "a lane's task commit carries the message the function builds", %{tmp_dir: root} do
    fixture(root, "x")

    assert {_, 0} = task_commit(root, [@change, "2.1", "--trailer", @coauthor])

    task = %{id: "2.1", text: "Add the profile reader in lagrange_loop"}
    assert body(root) == TaskCommit.message(@change, task, [@coauthor]) <> "\n"
    assert body(root) =~ "\n\nChange: #{@change}\nTask: 2.1\n#{@coauthor}\n"
    assert {"", 0} = System.cmd("git", ~w(status --porcelain), cd: root)
  end

  @tag scenario: "coding-loop/FR-267/S1"
  test "a task commit that deletes assertions is refused with nothing committed", %{tmp_dir: root} do
    tests =
      "defmodule ProfileTest do\n  test \"a\" do\n    assert 1 == 1\n    assert 2 == 2\n    assert 3 == 3\n  end\nend\n"

    fixture(root, "x", %{"test/profile_test.exs" => tests})
    git(root, ~w(checkout -q -b work))

    put(
      root,
      "test/profile_test.exs",
      "defmodule ProfileTest do\n  test \"a\" do\n    assert 1 == 1\n  end\nend\n"
    )

    git(root, ~w(add test/profile_test.exs))
    before = head(root)

    assert {out, status} = task_commit(root, [@change, "2.1"])

    assert status != 0
    assert out =~ "assertion lines removed"
    assert head(root) == before
  end

  @tag scenario: "coding-loop/FR-145/S2"
  test "a trailer outside the list is named and nothing is committed", %{tmp_dir: root} do
    fixture(root, "x")
    before = head(root)

    assert {out, status} =
             task_commit(root, [@change, "2.1", "--trailer", "Reviewed-by: someone"])

    assert status != 0
    assert out =~ "trailer `Reviewed-by: someone` is not one of"
    assert head(root) == before
  end

  @tag scenario: "coding-loop/FR-145/S2"
  test "a task the staged tasks.md leaves open is named even when the working tree ticks it",
       %{tmp_dir: root} do
    fixture(root, " ")
    put(root, @tasks, tasks("x"))
    before = head(root)

    assert {out, status} = task_commit(root, [@change, "2.1"])

    assert status != 0
    assert out =~ "leaves task 2.1 open"
    assert head(root) == before
  end

  test "nothing staged, or a task the change does not have, is named", %{tmp_dir: root} do
    fixture(root, "x")

    assert {:error, "task 9.9 is not a task of " <> _} =
             TaskCommit.commit(root, @change, "9.9", [])

    git(root, ~w(reset -q))
    assert {:error, "nothing is staged" <> _} = TaskCommit.commit(root, @change, "2.1", [])
  end

  @tag scenario: "coding-loop/FR-237/S1"
  test "the subject holds the task's first sentence cut at a word boundary" do
    long = "Prove the test kit under rootless, after 3.5. As each account starts it runs more"

    assert TaskCommit.message("c", %{id: "3.6", text: long}, []) ==
             "Prove the test kit under rootless, after 3.5\n\nChange: c\nTask: 3.6\n"

    text = "Prove the test kit under rootless mode with every account that starts a lane"
    subject = "Prove the test kit under rootless mode with every"

    assert TaskCommit.message("c", %{id: "1.1", text: text}, [])
           |> String.starts_with?(subject <> "\n")

    assert TaskCommit.message("c", %{id: "1.1", text: String.duplicate("x", 80)}, []) ==
             "#{String.duplicate("x", 50)}\n\nChange: c\nTask: 1.1\n"
  end

  defp subject(text),
    do: TaskCommit.message("c", %{id: "1.1", text: text}, []) |> String.split("\n") |> hd()

  test "the subject keeps backticked spans whole, drops brace markers and ends on a whole phrase" do
    long =
      "Write `coding-loop/FR-237/S1` first in `packages/lagrange_loop/test/lagrange/loop/parked_plan_test.exs`; red while the tick plans"

    pair =
      "Name `coding-loop/FR-145/S1` and `coding-loop/FR-237/S1` to `{person: machine}` {person: machine}"

    assert subject(long) == "Write `coding-loop/FR-237/S1` first"
    assert subject(pair) == "Name `coding-loop/FR-145/S1`"
    assert subject("Ask `{person: machine}` first {tokens: 5}") == "Ask `{person: machine}` first"
    assert subject("Name the host in `hosts.md` {tokens: 20000}") == "Name the host in `hosts.md`"
    assert subject("Keep `a. b` as one span. Then more") == "Keep `a. b` as one span"

    for text <- [long, pair] do
      subject = subject(text)
      assert String.length(subject) <= 50
      assert rem(length(String.split(subject, "`")) - 1, 2) == 0, subject
      refute subject =~ ~r/\s(in|and|the|of|to)$/
    end
  end

  @tag scenario: "coding-loop/FR-237/S3"
  test "every open change name gives a subject the commit-msg hook accepts", %{tmp_dir: tmp} do
    repo = Path.expand("../../..", __DIR__)

    names =
      repo |> Path.join("openspec/changes") |> File.ls!() |> Enum.sort_by(&(-String.length(&1)))

    text = String.duplicate("word ", 18)

    for name <- Enum.take(names, 20) do
      message = TaskCommit.message(name, %{id: "12.12", text: text}, [])
      [subject | _] = String.split(message, "\n")
      assert String.length(subject) <= 72

      file = Path.join(tmp, "MSG")
      File.write!(file, message)

      assert {_, 0} =
               System.cmd(Path.join(repo, "packages/gatehouse/priv/githooks/commit-msg"), [file],
                 cd: repo,
                 stderr_to_stdout: true
               )
    end
  end

  # protects: coding-loop/FR-521 - a lane commits its ticked tasks in one commit

  defp three(box, evidence \\ fn _id -> true end) do
    lines = fn id ->
      if evidence.(id),
        do:
          "  Fault-injection: lib/profile.ex -- return nil\n  Caught-by: test/profile_test.exs -- reads nil\n",
        else: "  Fault-injection: lib/profile.ex -- return nil\n"
    end

    """
    ## 1. Profiles

    - [#{box}] 1.1 Add the profile reader in lagrange_loop and its whole wiring
    #{if box == "x", do: lines.("1.1"), else: ""}- [#{box}] 1.2 Add the profile writer
    #{if box == "x", do: lines.("1.2"), else: ""}
    ## 2. Docs

    - [#{box}] 2.1 Describe profiles in the guide
    #{if box == "x", do: lines.("2.1"), else: ""}
    """
  end

  # The base commit holds three open tasks; a lane branch stages a source
  # file and `body` as tasks.md.
  defp ticked_fixture(root, body) do
    config(root, [])
    change(root, @change, %{"tasks.md" => three(" ")})
    git_init(root)
    commit(root, "Base")
    git(root, ["switch", "-q", "-c", "lane/profiles"])
    put(root, "lib/profile.ex", "defmodule Profile do\nend\n")
    put(root, @tasks, body)
    git(root, ["add", "lib/profile.ex", @tasks])
  end

  @tag scenario: "coding-loop/FR-521/S1"
  test "three newly ticked tasks make one commit", %{tmp_dir: root} do
    ticked_fixture(root, three("x"))

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [@coauthor])

    [subject | _] = String.split(body(root), "\n")
    assert String.starts_with?(subject, "3 tasks: Add the profile reader")
    assert String.length(subject) <= 50
    assert body(root) =~ "\n\nChange: #{@change}\nTask: 1.1\nTask: 1.2\nTask: 2.1\n#{@coauthor}\n"
    assert length(Regex.scan(~r/^Change: /m, body(root))) == 1
  end

  @tag scenario: "coding-loop/FR-521/S2"
  test "nothing newly ticked is refused and HEAD stays", %{tmp_dir: root} do
    ticked_fixture(root, three(" "))
    head = head(root)

    assert {:error, reason} = TaskCommit.commit_ticked(root, @change, [])
    assert reason =~ "ticks no task that HEAD leaves open"
    assert head(root) == head
  end

  @tag scenario: "coding-loop/FR-521/S2"
  test "ticks only in the working tree are not taken", %{tmp_dir: root} do
    ticked_fixture(root, three(" "))
    put(root, @tasks, three("x"))
    head = head(root)

    assert {:error, _reason} = TaskCommit.commit_ticked(root, @change, [])
    assert head(root) == head
  end

  @tag scenario: "coding-loop/FR-521/S3"
  test "a tick without its Caught-by line is refused naming the task", %{tmp_dir: root} do
    ticked_fixture(root, three("x", &(&1 != "1.2")))
    head = head(root)

    assert {:error, reason} = TaskCommit.commit_ticked(root, @change, [])
    assert reason =~ "task 1.2 has no `Caught-by:` line"
    refute reason =~ "task 1.1"
    assert head(root) == head
  end

  @tag scenario: "coding-loop/FR-521/S3"
  test "TASK and --ticked together are refused", %{tmp_dir: root} do
    ticked_fixture(root, three("x"))
    head = head(root)

    assert {out, status} = task_commit(root, [@change, "1.1", "--ticked"])
    assert status != 0
    assert out =~ "not both"
    assert head(root) == head
  end

  @tag scenario: "coding-loop/FR-521/S4"
  test "the lane report reads the one commit's ticks from tasks.md", %{tmp_dir: root} do
    ticked_fixture(root, three("x"))
    assert {_, 0} = task_commit(root, [@change, "--ticked"])

    assert {:ok, report} = Gatehouse.OpenSpec.Lane.report(root)
    items = report["tasks"]["items"]
    assert Enum.map(items, & &1["id"]) == ["1.1", "1.2", "2.1"]
    assert Enum.all?(items, & &1["complete"])
    assert Enum.all?(items, &(&1["caught_by"] =~ "test/profile_test.exs"))
  end
end
