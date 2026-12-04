defmodule Gatehouse.OpenSpec.TaskLedgerPersonTest do
  @moduledoc "A person's commit sanctions its own rewrite of a task text (`verification/FR-1423`)."
  # protects: verification/FR-1423, a task text rewritten by a person's commit for that change passes the ledger
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.TaskLedger

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]
  @tasks "openspec/changes/grade/tasks.md"
  @person ["Approved-By: person", "Approval-Rule: by-name", "Person: P"]

  @base """
  ## 2. Diff checks

  - [x] 2.1 Add the test integrity rule.
    Caught-by: `test/a_test.exs`.
  - [ ] 2.2 Add the read-only step.
  - [ ] 2.3 Add the task ledger.
  """

  @rewritten String.replace(
               @base,
               "Add the read-only step.",
               "Add the read-only step, by SCR-002."
             )

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit!(dir, trailers \\ []) do
    git!(dir, ["add", "-A"])
    flags = Enum.flat_map(trailers, &["--trailer", &1])
    git!(dir, @author ++ ["commit", "-q", "--allow-empty", "-m", "c"] ++ flags)
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp work!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @tasks, @base)
    commit!(dir)
    git!(dir, ["checkout", "-q", "-b", "work"])
    dir
  end

  defp run(dir),
    do:
      TaskLedger.run(dir,
        base: "main",
        openspec_root: "openspec",
        actor: :agent,
        tick_requires: []
      )

  describe "verification/FR-1423/S1" do
    @describetag scenario: "verification/FR-1423/S1"

    test "a person's rewrite on a lane passes and its line names the commit", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, @rewritten)
      sha = commit!(dir, @person ++ ["Change: grade"])

      assert {:ok, line} = run(dir)
      assert line =~ "person commit #{sha}"
    end
  end

  describe "verification/FR-1423/S2" do
    @describetag scenario: "verification/FR-1423/S2"

    test "an agent commit that changes the text again blocks", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, @rewritten)
      commit!(dir, @person ++ ["Change: grade"])
      put!(dir, @tasks, String.replace(@rewritten, "by SCR-002", "by the agent"))
      commit!(dir, ["Change: grade"])

      assert {:error, message} = run(dir)
      assert message =~ "changed the text of task 2.2"
    end
  end

  describe "verification/FR-1423/S3" do
    @describetag scenario: "verification/FR-1423/S3"

    test "trailers that name another change sanction nothing", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, @rewritten)
      commit!(dir, @person ++ ["Change: other"])

      assert {:error, message} = run(dir)
      assert message =~ "change grade changed the text of task 2.2"
    end
  end

  describe "verification/FR-1423/S4" do
    @describetag scenario: "verification/FR-1423/S4"

    test "a person's commit that loses a task still reports it", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, String.replace(@rewritten, "- [ ] 2.3 Add the task ledger.\n", ""))
      commit!(dir, @person ++ ["Change: grade"])

      assert {:error, message} = run(dir)
      assert message =~ "change grade lost task 2.3"
      refute message =~ "task 2.2"
    end
  end

  describe "verification/FR-1423/S5" do
    @describetag scenario: "verification/FR-1423/S5"

    test "an uncommitted edit after the person's commit is reported", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, @rewritten)
      commit!(dir, @person ++ ["Change: grade"])
      put!(dir, @tasks, String.replace(@rewritten, "by SCR-002", "by SCR-003"))

      assert {:error, message} = run(dir)
      assert message =~ "changed the text of task 2.2"
      assert message =~ "SCR-003"
    end
  end

  describe "verification/FR-1423/S6" do
    @describetag scenario: "verification/FR-1423/S6"

    test "a commit with only Approved-By and Change is an agent edit", %{tmp_dir: dir} do
      work!(dir)
      put!(dir, @tasks, @rewritten)
      commit!(dir, ["Approved-By: person", "Change: grade"])

      assert {:error, message} = run(dir)
      assert message =~ "changed the text of task 2.2"
    end
  end
end
