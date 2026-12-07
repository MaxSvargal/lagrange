# protects: testing/FR-1344 - an actor's commit passes only on a green verdict recorded on its tree.
# protects: testing/FR-1217 - a gate killed by a signal records no verdict.
Code.require_file("../support/commit_gate_fixture.exs", __DIR__)

defmodule Gatehouse.GithooksCommitGateKilledTest do
  use ExUnit.Case, async: true

  import Gatehouse.Tests.CommitGateFixture

  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  for signal <- ~w(TERM KILL) do
    @tag subject: "testing/FR-1344"
    test "a gate VM killed by #{signal} mid-run refuses the commit", %{tmp_dir: root} do
      fx = fixture(root)
      tree = stage(fx, source(:hang))

      committing = Task.async(fn -> commit(fx, "orchestrator") end)
      pid = vm_pid(fx.vm, 600)
      assert {_, 0} = System.cmd("kill", ["-#{unquote(signal)}", pid])
      assert {out, status} = Task.await(committing, 600_000)

      assert status != 0, out
      assert commits(fx) == "1\n"
      assert out =~ "the commit is refused"
      assert Verdicts.fetch(fx.project, tree, "precommit") == nil
    end
  end

  defp vm_pid(file, tries) do
    case File.read(file) do
      {:ok, pid} ->
        pid

      {:error, :enoent} when tries > 0 ->
        Process.sleep(500)
        vm_pid(file, tries - 1)
    end
  end
end
