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

  @tag scenario: "coding-loop/FR-607/S3"
  test "a lane's --subject is used as given, outside ASCII too", %{tmp_dir: root} do
    fixture(root, "x")

    assert {_, 0} = task_commit(root, [@change, "2.1", "--subject", "Caf\u00e9 menu"])
    assert root |> body() |> String.split("\n") |> hd() == "Caf\u00e9 menu"
  end

  test "ascii: skips a marker or note subject outside ASCII, never a given subject" do
    task = %{id: "2.1", text: "Check {subject: V\u00e9rifier}"}
    ascii = &TaskCommit.message("c", task, [], [{:ascii, true} | &1])

    assert "Check the stock\n" <> _ = ascii.(note: "Check the stock")
    assert "C 2.1\n" <> _ = ascii.(note: "Le caf\u00e9")
    assert "Caf\u00e9\n" <> _ = ascii.(subject: "Caf\u00e9")
    assert "V\u00e9rifier\n" <> _ = TaskCommit.message("c", task, [], note: "Check the stock")
  end

  defp given(subject, id \\ "1.1"),
    do: TaskCommit.message("c", %{id: id, text: "x"}, [], subject: subject)

  @tag scenario: "coding-loop/FR-237/S1"
  test "a given subject is its first sentence cut at a word boundary" do
    long = "Prove the test kit under rootless, after 3.5. As each account starts it runs more"

    assert given(long, "3.6") ==
             "Prove the test kit under rootless, after 3.5\n\nChange: c\nTask: 3.6\n"

    text = "Prove the test kit under rootless mode with every account that starts a lane"
    subject = "Prove the test kit under rootless mode with every"

    assert given(text) |> String.starts_with?(subject <> "\n")

    assert given(String.duplicate("x", 80)) ==
             "#{String.duplicate("x", 50)}\n\nChange: c\nTask: 1.1\n"
  end

  defp subject(text), do: given(text) |> String.split("\n") |> hd()

  test "a given subject keeps backticked spans whole, drops brace markers and ends on a whole phrase" do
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

    for name <- Enum.take(names, 20), id <- ["1.1", "12.10"] do
      message = TaskCommit.message(name, %{id: id, text: text}, [])
      [subject | _] = String.split(message, "\n")
      assert String.length(subject) <= 50, subject
      assert String.ends_with?(subject, " " <> id), subject
      refute subject =~ "word"

      file = Path.join(tmp, "MSG")
      File.write!(file, message)

      assert {_, 0} =
               System.cmd(Path.join(repo, "packages/gatehouse/priv/githooks/commit-msg"), [file],
                 cd: repo,
                 stderr_to_stdout: true
               )
    end
  end

  defp titled(change, id),
    do: TaskCommit.message(change, %{id: id, text: "x"}, []) |> String.split("\n") |> hd()

  @tag scenario: "coding-loop/FR-237/S8"
  test "a numbered change name loses its number" do
    assert titled("08-add-notifications-and-integration-framework", "5.3") ==
             "Add notifications and integration framework 5.3"
  end

  @tag scenario: "coding-loop/FR-237/S9"
  test "a long change name is cut at a whole word with no dangling word" do
    subject = titled("fix-three-product-lane-tooling-defects-found-on-1115", "3.6")

    assert subject == "Fix three product lane tooling defects found 3.6"
    assert String.length(subject) <= 50
  end

  @tag scenario: "coding-loop/FR-237/S12"
  test "with no subject given the subject is the change title and the task id, never the task text" do
    text =
      "Write `coding-loop/FR-237/S1` to `S3` first in `test/delivery_retry_test.exs`; then add the backoff"

    assert TaskCommit.message(
             "deliver-outbound-messages-with-receipts",
             %{id: "2.1", text: text},
             []
           )
           |> String.starts_with?("Deliver outbound messages with receipts 2.1\n\n")
  end

  # protects: coding-loop/FR-237/S4 to S7 and S10 - a product whose commit-msg hook refuses text outside ASCII

  # Russian for "add the stock check", written as escapes so this file stays ASCII.
  @russian "\u0414\u043E\u0431\u0430\u0432\u0438\u0442\u044C \u043F\u0440\u043E\u0432\u0435\u0440\u043A\u0443 \u043E\u0441\u0442\u0430\u0442\u043A\u0430"

  @ascii_hook """
  #!/bin/sh
  if head -n 1 "$1" | LC_ALL=C grep -q '[^ -~]'; then
    echo "commit-msg: the subject holds a character outside ASCII" >&2
    exit 1
  fi
  """

  # A repository whose commit-msg hook refuses a subject outside ASCII, with
  # task 2.1 of `change` open at the base and staged ticked as `line`.
  defp product(root, change, line) do
    tasks = fn box -> "## 2. Stock\n\n- [#{box}] 2.1 #{line}\n" end
    config(root, [])
    change(root, change, %{"tasks.md" => tasks.(" ")})
    put(root, ".githooks/commit-msg", @ascii_hook)
    File.chmod!(Path.join(root, ".githooks/commit-msg"), 0o755)
    git_init(root)
    git(root, ~w(config core.hooksPath .githooks))
    commit(root, "Base")
    put(root, "lib/stock.ex", "defmodule Stock do\nend\n")
    put(root, "openspec/changes/#{change}/tasks.md", tasks.("x"))
    git(root, ["add", "-A"])
  end

  defp first_line(root), do: root |> body() |> String.split("\n") |> hd()

  @tag scenario: "coding-loop/FR-237/S4"
  test "--subject gives an English subject for a task in another language", %{tmp_dir: root} do
    product(root, "c", @russian)

    assert {_, 0} = task_commit(root, ["c", "2.1", "--subject", "Add the stock check"])

    assert first_line(root) == "Add the stock check"
    assert body(root) =~ "\n\nChange: c\nTask: 2.1\n"
  end

  @tag scenario: "coding-loop/FR-237/S5"
  test "a {subject:} marker gives the subject in a lane and in the loop", %{tmp_dir: root} do
    product(root, "c", @russian <> " {subject: Add the stock check}")
    base = head(root)

    assert {_, 0} = task_commit(root, ["c", "2.1"])
    assert first_line(root) == "Add the stock check"

    git(root, ["reset", "-q", "--soft", base])
    assert {:ok, _} = TaskCommit.commit(root, "c", "2.1", [], note: "From the note")
    assert first_line(root) == "Add the stock check"
    refute body(root) =~ "{subject:"
  end

  @tag scenario: "coding-loop/FR-237/S5"
  test "--subject goes before the marker" do
    task = %{id: "2.1", text: "Check {subject: From the marker}"}

    assert TaskCommit.message("c", task, [], subject: "From the option", note: "From the note")
           |> String.starts_with?("From the option\n")

    assert TaskCommit.message("c", task, [], note: "From the note")
           |> String.starts_with?("From the marker\n")
  end

  @tag scenario: "coding-loop/FR-237/S7"
  test "a subject the hook refuses names the ways out and commits nothing", %{tmp_dir: root} do
    product(root, "c", @russian)
    before = head(root)

    assert {out, status} = task_commit(root, ["c", "2.1", "--subject", @russian])

    assert status != 0
    assert out =~ "the subject holds a character outside ASCII"
    assert out =~ "--subject"
    assert out =~ "{subject:"
    assert head(root) == before
  end

  @tag scenario: "coding-loop/FR-237/S10"
  test "a task in another language commits with no subject given", %{tmp_dir: root} do
    product(root, "add-stock-check", @russian)

    assert {_, 0} = task_commit(root, ["add-stock-check", "2.1"])

    assert first_line(root) == "Add stock check 2.1"
    assert body(root) =~ "\n\nChange: add-stock-check\nTask: 2.1\n"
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
    assert subject == "Add a profile reader 1.1 to 2.1"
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
  test "a tick whose no-behavior marker is on its note line needs no records", %{tmp_dir: root} do
    body =
      String.replace(
        three("x", &(&1 != "2.1")),
        "  Fault-injection: lib/profile.ex -- return nil\n\n",
        "  {no-behavior: docs only}\n\n"
      )

    ticked_fixture(root, body)

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [])
  end

  for marker <- [
        "{\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f: \u0442\u043e\u043b\u044c\u043a\u043e \u0434\u043e\u043a\u0443\u043c\u0435\u043d\u0442\u0430\u0446\u0438\u044f}",
        "{no behavior: docs only}"
      ] do
    @tag scenario: "spec-process/FR-006/S1"
    test "a tick marked #{marker} needs no records", %{tmp_dir: root} do
      body =
        String.replace(
          three("x", &(&1 != "2.1")),
          "  Fault-injection: lib/profile.ex -- return nil\n\n",
          "  #{unquote(marker)}\n\n"
        )

      ticked_fixture(root, body)

      assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [])
    end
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
