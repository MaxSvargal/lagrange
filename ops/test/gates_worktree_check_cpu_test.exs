defmodule Ops.GatesWorktreeCheckCpuTest do
  # protects: the worktree check's budget counts the CPU the check spends, so a loaded host's slow wall clock does not fail it and more work does (gates/FR-026 S3, SCR-001 of run-the-worktree-check-first-and-warm-new-lanes)
  # Not async: the in-VM measure counts the whole VM, so these run with no other test beside them.
  use ExUnit.Case, async: false

  alias Gatehouse.OpenSpec.Warm
  alias Ops.Gates.WorktreeCheck

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # One built native dependency, so the check lists its `priv/`.
  defp tree(root) do
    File.mkdir_p!(Path.join(root, "deps/nif/c_src"))
    File.mkdir_p!(Path.join(root, "deps/nif/priv"))
    File.write!(Path.join(root, "deps/nif/priv/nif_nif.so"), "elf")
    root
  end

  @tag scenario: "gates/FR-026/S3"
  test "a check that waits on a slow host but does little work passes", %{tmp_dir: root} do
    tree(root)

    waiting = fn path ->
      receive do
      after
        300 -> File.ls(path)
      end
    end

    {_cpu, wall, []} = WorktreeCheck.measure(fn -> Warm.check(root, ls: waiting) end)
    assert wall >= 300

    assert :ok =
             WorktreeCheck.run(root, check: &Warm.check(&1, ls: waiting), budget_ms: 100)
  end

  @tag scenario: "gates/FR-026/S3"
  test "a check that does more work than its budget fails naming the budget and the wall time", %{
    tmp_dir: root
  } do
    tree(root)
    {cpu0, _} = :erlang.statistics(:runtime)

    # Lists the directory again and again until the VM has spent 300 ms of CPU, however loaded the host.
    busy = fn path ->
      Stream.repeatedly(fn -> File.ls(path) end)
      |> Enum.find(fn _ -> elem(:erlang.statistics(:runtime), 0) - cpu0 > 300 end)
    end

    error =
      assert_raise Mix.Error, fn ->
        WorktreeCheck.run(root, check: &Warm.check(&1, ls: busy), budget_ms: 100)
      end

    assert Exception.message(error) =~ "of CPU, over its budget of 100 ms"
    assert Exception.message(error) =~ "ms wall"
  end

  test "the step's own run measures the check in a child and passes a warm tree", %{tmp_dir: root} do
    assert :ok = WorktreeCheck.run(tree(root))
  end
end
