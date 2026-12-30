defmodule Ops.ProposalChecksStepTest do
  # protects: verification/FR-1305
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp step, do: Enum.find(Ops.Gates.list(:precommit), &(&1.name == "proposal_checks"))

  defp plan(paths),
    do: Gatehouse.Planner.plan(step(), paths, &Ops.DiffScope.plan(&1, &2, fn _ -> {:ok, ""} end))

  @tag scenario: "verification/FR-1305/S1"
  test "a changed design or proposal runs the step" do
    assert step() != nil
    refute plan(["openspec/changes/x/design.md"]) == :skip
    refute plan(["openspec/changes/x/proposal.md"]) == :skip
  end

  @tag scenario: "verification/FR-1305/S2"
  test "a source-only diff skips the step" do
    assert plan(["packages/gatehouse/lib/gatehouse.ex", "openspec/changes/x/tasks.md"]) == :skip
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp proposal!(dir, id, cited) do
    path = Path.join(dir, "openspec/changes/#{id}")
    File.mkdir_p!(path)
    File.write!(Path.join(path, ".openspec.yaml"), "status: draft\ncreated: 2026-11-20\n")
    File.write!(Path.join(path, "proposal.md"), "## Why\n\nLost rows at `#{cited}`.\n")
  end

  defp lane!(dir) do
    origin =
      Path.join(dir, "openspec/changes/archive/2026-11-15-learn-from-each-incident/specs/v")

    File.mkdir_p!(origin)
    File.write!(Path.join(origin, "spec.md"), "x")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/rows.ex"), "a\nb\nc\n")
    proposal!(dir, "theirs", "lib/rows.ex:900")
    git!(dir, ["init", "-q", "-b", "main"])
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    git!(dir, ["checkout", "-q", "-b", "work"])
  end

  @tag scenario: "verification/FR-1305/S1"
  test "a broken citation of the change the diff touches fails naming it", %{tmp_dir: dir} do
    lane!(dir)
    proposal!(dir, "mine", "lib/rows.ex:70")

    assert {:error, text} = Ops.ProposalChecks.run(dir, base: "main")
    assert text =~ "mine: `lib/rows.ex:70`: lib/rows.ex has 3 lines"
    refute text =~ "theirs"
  end

  @tag scenario: "verification/FR-1305/S3"
  test "another change's broken citation refuses nothing", %{tmp_dir: dir} do
    lane!(dir)
    proposal!(dir, "mine", "lib/rows.ex:2")

    assert Ops.ProposalChecks.run(dir, base: "main") == :ok

    assert {:error, text} = Ops.ProposalChecks.run(dir, base: "no-such-ref")
    assert text =~ "theirs: `lib/rows.ex:900`"
  end

  test "the step's key holds the base its diff is read from" do
    assert step().inputs.() == Gatehouse.Base.inputs(Gatehouse.Config.root())
  end
end
