defmodule Gatehouse.OpenSpec.TaskLedgerGateTest do
  @moduledoc "A tick holds only what the task gate proved (`verification/FR-10453`)."
  # protects: verification/FR-10453 a tick is refused while its task defers or waits, or while the task gate did not run its Caught-by file green
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO, only: [capture_io: 1]

  alias Gatehouse.OpenSpec.TaskLedger

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @tasks "openspec/changes/grade/tasks.md"
  @requires ["Fault-injection:", "Caught-by:"]
  @open "- [ ] 2.2 Add the read-only step.\n"
  @base "## 2. Diff checks\n\n" <> @open
  @record "  Fault-injection: lib/a.ex -- read once.\n  Caught-by: test/a_test.exs:3 -- \"reads once\"\n"

  setup %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @tasks, @base)
    put!(dir, "lib/a.ex", "")
    put!(dir, "test/a_test.exs", "")
    git!(dir, ["add", "-A"])
    git!(dir, @author ++ ["commit", "-q", "-m", "c"])
    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp tick(dir, line, notes \\ @record),
    do: put!(dir, @tasks, String.replace(@base, @open, line <> notes))

  defp result(dir, passed) do
    path = Path.join(dir, "task_gate.json")
    File.write!(path, JSON.encode!(%{"passed" => passed}))
    path
  end

  defp run(dir, opts),
    do:
      TaskLedger.run(
        dir,
        Keyword.merge(
          [base: "main", openspec_root: "openspec", actor: :agent, tick_requires: @requires],
          opts
        )
      )

  @tag scenario: "verification/FR-10453/S1"
  test "a tick whose Caught-by file the task gate ran green passes", %{tmp_dir: dir} do
    tick(dir, "- [x] 2.2 Add the read-only step.\n")
    assert run(dir, gate_result: result(dir, ["test/a_test.exs"])) == :ok
  end

  @tag scenario: "verification/FR-10453/S2"
  test "a tick whose Caught-by file did not run green in the task gate is refused",
       %{tmp_dir: dir} do
    tick(dir, "- [x] 2.2 Add the read-only step.\n")

    assert {:error, message} = run(dir, gate_result: result(dir, ["test/b_test.exs"]))
    assert message =~ "task 2.2"
    assert message =~ "test/a_test.exs"

    assert {:error, _} = run(dir, gate_result: Path.join(dir, "missing.json"))
    assert run(dir, []) == :ok
  end

  @tag scenario: "verification/FR-10453/S8"
  test "a tick HEAD holds was proven by its own task gate; only the ticks of this commit are judged",
       %{tmp_dir: dir} do
    tick(dir, "- [x] 2.2 Add the read-only step.\n")
    assert TaskLedger.to_prove(dir, @tasks) |> Enum.map(&elem(&1, 1)) == ["test/a_test.exs"]

    git!(dir, @author ++ ["commit", "-q", "-am", "2.2"])
    assert TaskLedger.to_prove(dir, @tasks) == []
    assert run(dir, gate_result: result(dir, [])) == :ok

    later =
      "- [x] 2.3 Next.\n  Fault-injection: lib/a.ex -- b\n  Caught-by: test/a_test.exs -- b\n"

    put!(dir, @tasks, File.read!(Path.join(dir, @tasks)) <> later)
    assert {:error, message} = run(dir, gate_result: result(dir, []))
    assert message =~ "task 2.3"
    refute message =~ "task 2.2"
  end

  @tag scenario: "verification/FR-10453/S3"
  test "a tick holding a later or waits note is refused, in or out of a task gate",
       %{tmp_dir: dir} do
    tick(dir, "- [x] 2.2 Add the read-only step. {later: live check}\n")
    assert {:error, message} = run(dir, [])
    assert message =~ "task 2.2"
    assert message =~ "{later:}"

    tick(dir, "- [x] 2.2 Add the read-only step.\n", @record <> "  Waits on 2.1 landing.\n")
    assert {:error, _} = run(dir, gate_result: result(dir, ["test/a_test.exs"]))
  end

  test "verification/FR-10453 a tick whose text quotes a later marker in backticks holds no deferral",
       %{tmp_dir: dir} do
    tick(
      dir,
      "- [x] 2.2 Add the read-only step.\n",
      @record <> "  Verify: `deferred?/1` reads `{later: REASON}`.\n"
    )

    assert run(dir, []) == :ok

    tick(
      dir,
      "- [x] 2.2 Add the read-only step.\n",
      @record <> "  Verify: `deferred?/1` reads it. {later: v3}\n"
    )

    assert {:error, message} = run(dir, [])
    assert message =~ "{later:}"
  end

  test "a behaviour tick whose record says its tests did not run is refused in the task gate and by the record check",
       %{tmp_dir: dir} do
    for note <- [
          "  Verify: none of its tests have run: docker is down for this user.\n",
          "  Verify: the tests were not run here; the proof is the runner's check.\n",
          "  Verify: тесты в этой копии не запускались.\n"
        ] do
      tick(dir, "- [x] 2.2 Add the read-only step.\n", note <> @record)
      green = result(dir, ["test/a_test.exs"])
      assert {:error, message} = run(dir, gate_result: green), note
      assert message =~ "task 2.2"
      assert message =~ "did not run"
      assert run(dir, []) == :ok

      body = "- [ ] 2.2 A.\n" <> note <> @record
      assert [_] = TaskLedger.unnoted_once_ticked(body, "2.2", @requires, dir)
    end

    tick(
      dir,
      "- [x] 2.2 Add the read-only step.\n",
      "  Verify: `mix test test/a_test.exs` ran green.\n" <> @record
    )

    assert run(dir, gate_result: result(dir, ["test/a_test.exs"])) == :ok

    body = "- [ ] 2.2 A. {no-behavior: docs}\n  Tests not run: docs only.\n"
    assert TaskLedger.unnoted_once_ticked(body, "2.2", @requires, dir) == []
  end

  test "the Caught-by paths of a task" do
    [task] =
      TaskLedger.tasks("- [x] 2.2 A.\n" <> @record <> "  Caught-by: `test/b_test.exs` -- b\n")

    assert TaskLedger.caught_by(task) == ["test/a_test.exs", "test/b_test.exs"]
  end

  # protects: coding-loop/FR-12492 a project whose gates list no ledger step still has its ticks judged
  @tag scenario: "coding-loop/FR-12492/S3"
  test "the ledger runs by name in a project whose gates do not list it", %{tmp_dir: dir} do
    put!(dir, ".gatehouse.exs", ~s([base: "main", gates: [precommit: []]]\n))

    out =
      capture_io(fn ->
        assert Gatehouse.StepRun.main(["task_ledger", "--format", "json"], dir) == 0
      end)

    assert out =~ ~s("step":"task_ledger")
    assert out =~ ~s("status":"passed")
  end
end
