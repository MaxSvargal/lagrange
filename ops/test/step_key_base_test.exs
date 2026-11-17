defmodule Ops.StepKeyBaseTest do
  @moduledoc "`testing/FR-1186/S3`: a step that diffs against the base keys its pass on the commit the diff starts from."
  # The base override is VM-wide, so the module runs alone.
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  @based ~w(source_rules replay_keys loop.rehearsal)

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp commit!(dir, rel, body) do
    File.write!(Path.join(dir, rel), body)
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", rel])
  end

  # A repository on `main`, a lane cut from it with one commit of its own.
  defp repo!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    commit!(dir, "a.txt", "a\n")
    git!(dir, ["checkout", "-q", "-b", "lane"])
    commit!(dir, "lane.txt", "lane\n")
    dir
  end

  setup do
    Gatehouse.Config.put_override(:base_env, :unset)
    on_exit(fn -> Gatehouse.Config.delete_override(:base_env) end)
  end

  @tag scenario: "testing/FR-1186/S3"
  test "the steps that diff against the base take the base's inputs" do
    steps = Enum.filter(Ops.Gates.list(:prepush), &(&1.name in @based))
    assert Enum.map(steps, & &1.name) |> Enum.sort() == Enum.sort(@based)

    for step <- steps do
      assert is_function(step.inputs, 0), "#{step.name} has no inputs"
      assert step.inputs.() == Gatehouse.Base.inputs(Ops.Gates.root()), step.name
    end
  end

  @tag scenario: "testing/FR-1186/S3"
  test "the inputs move with the fork, not with the base's name", %{tmp_dir: dir} do
    repo!(dir)
    before = Gatehouse.Base.inputs(dir)
    assert before =~ git!(dir, ["rev-parse", "main^{tree}"])

    git!(dir, ["checkout", "-q", "main"])
    commit!(dir, "b.txt", "b\n")
    git!(dir, ["checkout", "-q", "lane"])
    assert Gatehouse.Base.inputs(dir) == before

    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "merge", "-q", "--no-edit", "main"])
    moved = Gatehouse.Base.inputs(dir)
    refute moved == before
    assert moved =~ git!(dir, ["rev-parse", "main^{tree}"])

    git!(dir, ["checkout", "-q", "main"])
    assert Gatehouse.Base.inputs(dir) =~ "the branch is the base main"
  end
end
