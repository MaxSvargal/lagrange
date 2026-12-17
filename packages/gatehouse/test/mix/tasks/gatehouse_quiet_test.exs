defmodule Mix.Tasks.GatehouseQuietTest do
  @moduledoc "`coding-loop/FR-1651`: the quiet tools print problems, changed files and a job's end, never the whole stream."
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Quiet, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @compile_output """
  ==> lagrange_loop
  Compiling 3 files (.ex)
  Generated lagrange_loop app
      warning: variable "x" is unused (if the variable is not meant to be used, prefix it with an underscore)
      │
   12 │     x = 1
      │     ~
      │
      └─ lib/lagrange/loop/a.ex:12:5: Lagrange.Loop.A.f/0

      error: undefined function g/0 (expected Lagrange.Loop.B to define such a function)
      │
    7 │     g()
      │     ^
      │
      └─ lib/lagrange/loop/b.ex:7:5: Lagrange.Loop.B.h/0

  ** (CompileError) lib/lagrange/loop/b.ex: cannot compile module Lagrange.Loop.B (errors have been logged)
  """

  @test_output """
  Running ExUnit with seed: 1, max_cases: 2
  ......

    1) test adds two numbers (Lagrange.Loop.ATest)
       test/lagrange/loop/a_test.exs:5
       Assertion with == failed
       code:  assert 1 + 1 == 3
       left:  2
       right: 3
       stacktrace:
         test/lagrange/loop/a_test.exs:6: (test)

  .....
  Finished in 0.4 seconds (0.1s async, 0.3s sync)
  12 tests, 1 failure
  """

  describe "detached precommit" do
    alias Gatehouse.{Gates, Quiet.Precommit, Verdicts}

    setup %{tmp_dir: dir} do
      git!(dir, ["init", "-q", "-b", "main"])
      Config.put_scoped(:root, dir)
      File.write!(Path.join(dir, "input"), "before")
      {:ok, root: dir, mix: Path.join(dir, ".git/fake mix")}
    end

    defp executable(path, body) do
      File.write!(path, "#!/bin/sh\n[ \"$1\" = precommit ] || exit 42\n" <> body)
      File.chmod!(path, 0o755)
      path
    end

    @tag scenario: "testing/FR-9181/S1"
    test "one live job per worktree, a timeout leaves it running and its exit wins over output",
         %{root: root, mix: mix} do
      executable(mix, """
      while [ ! -f .git/release ]; do sleep 0.05; done
      echo 'quiet test: exit 0'
      exit 3
      """)

      {id, log} = Precommit.start(root, mix)

      try do
        assert {^id, ^log} = Precommit.start(root, mix)

        assert catch_exit(Task.run(["wait", "precommit", id, "--timeout", "0"])) ==
                 {:shutdown, 75}

        assert Enum.any?(lines(), &String.contains?(&1, "running"))
        File.write!(Path.join(root, "input"), "changed")
        assert_raise Mix.Error, ~r/tree changed/, fn -> Precommit.start(root, mix) end
      after
        File.touch!(Path.join(root, ".git/release"))
      end

      assert catch_exit(Task.run(["wait", "precommit", id])) == {:shutdown, 3}
      assert List.last(lines()) == "quiet precommit: exit 3"
    end

    @tag scenario: "testing/FR-9181/S4"
    test "two worktrees share a frozen job until its inputs change", %{root: root, mix: mix} do
      git!(root, ["add", "input"])

      git!(root, [
        "-c",
        "user.name=test",
        "-c",
        "user.email=test@example.org",
        "commit",
        "-qm",
        "base"
      ])

      other = root <> "-peer"
      git!(root, ["worktree", "add", "-q", "--detach", other, "HEAD"])
      on_exit(fn -> File.rm_rf(other) end)
      for dir <- [root, other], do: File.write!(Path.join(dir, "input"), "submitted")

      executable(mix, """
      until [ -f "$(dirname "$0")/release" ]; do sleep 0.05; done
      cat input
      exit 3
      """)

      {id, log} = Precommit.start(root, mix, :snapshot)

      try do
        assert {^id, ^log} = Precommit.start(other, mix, :snapshot)
        File.write!(Path.join(root, "input"), "next task")
        assert_raise Mix.Error, ~r/tree changed/, fn -> Precommit.start(root, mix, :snapshot) end
      after
        File.touch!(Path.join(root, ".git/release"))
      end

      assert {3, ["submitted"]} = Precommit.wait(other, id, 10, 1)
      assert File.read!(Path.join(root, "input")) == "next task"
      assert length(String.split(git!(root, ["worktree", "list"]), "\n", trim: true)) == 2
    end

    @tag scenario: "testing/FR-9181/S5"
    test "only the gate can acknowledge a reusable verdict for its job", %{root: root, mix: mix} do
      tree = Gates.tree_hash(root)
      Gates.record_pass(root, tree)
      executable(mix, ~s(printf '%s' "$GATEHOUSE_PRECOMMIT_JOB" >.git/context))
      {id, _} = Precommit.start(root, mix)
      assert {75, _} = Precommit.wait(root, id, 5, 1)

      Config.put_scoped(:env, %{
        "GATEHOUSE_PRECOMMIT_JOB" => File.read!(Path.join(root, ".git/context"))
      })

      Gates.main(:precommit, gates: [])
      assert {0, _} = Precommit.wait(root, id, 5, 1)
    end

    @tag scenario: "testing/FR-9181/S3"
    test "lost or incomplete worker results give no pass", %{root: root, mix: mix} do
      executable(mix, "exit 4")
      {id, log} = Precommit.start(root, mix)
      assert catch_exit(Task.run(["wait", "precommit", id])) == {:shutdown, 4}
      File.write!(log <> ".exit", "truncated")
      assert catch_exit(Task.run(["wait", "precommit", id])) == {:shutdown, 75}
      assert_raise Mix.Error, fn -> Task.run(["wait", "precommit", "../unknown"]) end
    end

    @tag scenario: "testing/FR-9181/S2"
    test "a pass belongs to the submitted tree and this job", %{root: root, mix: mix} do
      executable(mix, ~s(printf '%s' "$GATEHOUSE_PRECOMMIT_JOB" >.git/context))
      tree = Gates.tree_hash(root)
      Gates.record_pass(root, tree)
      {id, _} = Precommit.start(root, mix)
      assert catch_exit(Task.run(["wait", "precommit", id])) == {:shutdown, 75}
      lines()

      Config.put_scoped(:env, %{
        "GATEHOUSE_PRECOMMIT_JOB" => File.read!(Path.join(root, ".git/context"))
      })

      Gates.record_pass(root, tree)
      assert :ok = Task.run(["wait", "precommit", id])
      assert List.last(lines()) == "quiet precommit: exit 0"

      File.write!(Path.join(root, "input"), "after")
      other = Gates.tree_hash(root)
      refute other == tree
      assert catch_exit(Gates.record_pass(root, other)) == {:shutdown, 75}
      assert Verdicts.fetch(root, other, "precommit") == nil
      assert catch_exit(Task.run(["wait", "precommit", id])) == {:shutdown, 75}
    end
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  defp with_mix(output, status, fun) do
    Config.with_scoped(:quiet_mix, fn args -> fun.(args) && {output, status} end, fn ->
      catch_exit(Task.run(["compile"]))
    end)
  end

  @tag scenario: "coding-loop/FR-1651/S2"
  test "a compile prints each warning and error with its file and line, then one summary" do
    assert with_mix(@compile_output, 1, fn ["compile"] -> true end) == {:shutdown, 1}

    assert lines() == [
             ~s|lib/lagrange/loop/a.ex:12: warning: variable "x" is unused (if the variable is not meant to be used, prefix it with an underscore)|,
             "lib/lagrange/loop/b.ex:7: error: undefined function g/0 (expected Lagrange.Loop.B to define such a function)",
             "error: (CompileError) lib/lagrange/loop/b.ex: cannot compile module Lagrange.Loop.B (errors have been logged)",
             "quiet compile: exit 1, 2 errors, 1 warnings"
           ]
  end

  @tag scenario: "coding-loop/FR-1651/S2"
  test "a test run prints the failing test with its file and line and the totals" do
    Config.with_scoped(
      :quiet_mix,
      fn ["test", "--no-color", "test/a_test.exs"] ->
        {@test_output, 2}
      end,
      fn ->
        assert catch_exit(Task.run(["test", "test/a_test.exs"])) == {:shutdown, 2}
      end
    )

    out = lines()
    assert hd(out) == "1) test adds two numbers (Lagrange.Loop.ATest)"
    assert "    test/lagrange/loop/a_test.exs:5" in out
    assert "    right: 3" in out
    refute Enum.any?(out, &(&1 =~ "Running ExUnit" or &1 =~ "stacktrace"))
    assert "12 tests, 1 failure" in out
    assert List.last(out) == "quiet test: exit 2, 1 failing tests"
  end

  @tag scenario: "coding-loop/FR-1651/S2"
  test "a clean compile prints only its summary and a silent failure its tail" do
    Config.with_scoped(
      :quiet_mix,
      fn _ -> {"Compiling 3 files (.ex)\nGenerated a app\n", 0} end,
      fn ->
        Task.run(["compile"])
      end
    )

    assert lines() == ["quiet compile: exit 0, 0 errors, 0 warnings"]

    Config.with_scoped(:quiet_mix, fn _ -> {"Unchecked dependencies\n  * jason\n", 1} end, fn ->
      assert catch_exit(Task.run(["compile"])) == {:shutdown, 1}
    end)

    assert lines() == [
             "Unchecked dependencies",
             "  * jason",
             "",
             "quiet compile: exit 1, 0 errors, 0 warnings"
           ]
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    out
  end

  @tag scenario: "coding-loop/FR-1651/S3"
  test "a format run prints only the files it changed", %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    File.mkdir_p!(Path.join(dir, "lib"))
    for name <- ~w(a b c), do: File.write!(Path.join(dir, "lib/#{name}.ex"), "#{name}\n")
    File.write!(Path.join(dir, "README.md"), "readme\n")

    format = fn ["format"] ->
      File.write!(Path.join(dir, "lib/b.ex"), "b formatted\n")
      {"lots of compile output\n", 0}
    end

    Config.with_scoped(:root, dir, fn ->
      Config.with_scoped(:quiet_mix, format, fn -> Task.run(["format"]) end)
    end)

    assert lines() == ["lib/b.ex", "quiet format: exit 0, 1 files changed"]
  end

  @tag scenario: "coding-loop/FR-1651/S4"
  test "wait blocks until the job's file is closed and prints its exit and tail", %{tmp_dir: dir} do
    log = Path.join(dir, "job.output")
    File.write!(log, "")

    script =
      ~s(exec >>"$1"; for i in 1 2 3 4 5 6; do echo line $i; done; ) <>
        "sleep 1; echo quiet test: exit 3, 1 failing tests"

    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        :exit_status,
        args: ["-c", script, "sh", log]
      ])

    started = System.monotonic_time(:millisecond)

    assert catch_exit(Task.run(["wait", log, "--tail", "3"])) == {:shutdown, 3}
    assert System.monotonic_time(:millisecond) - started >= 500

    assert lines() == [
             "line 6",
             "quiet test: exit 3, 1 failing tests",
             "",
             "quiet wait: exit 3"
           ]

    assert_receive {^port, {:exit_status, 0}}
  end

  @tag scenario: "coding-loop/FR-1651/S4"
  test "wait gives up at its timeout and says the job still runs", %{tmp_dir: dir} do
    log = Path.join(dir, "held.output")
    File.write!(log, "first\n")
    {:ok, io} = File.open(log, [:append])

    try do
      assert catch_exit(Task.run(["wait", log, "--timeout", "1"])) == {:shutdown, 1}
    after
      File.close(io)
    end

    assert lines() == ["first", "", "quiet wait: exit unknown, 1 still running"]
  end
end
