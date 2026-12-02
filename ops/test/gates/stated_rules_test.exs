# protects: verification/FR-1337 the platform repository configures the readonly globs and the tick evidence lines its rules name, and its readonly and task_ledger steps refuse an agent and report a person
defmodule Ops.Gates.StatedRulesTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../../..", __DIR__)

  # The repository's own `.gatehouse.exs`, read as the steps read it.
  defp config do
    {config, _binding} = Code.eval_file(Path.join(@root, ".gatehouse.exs"))
    config
  end

  defp globs, do: List.wrap(config()[:readonly])
  defp tick_requires, do: List.wrap(config()[:openspec][:tick_requires])

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    out
  end

  defp put!(dir, path, body) do
    path = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  # A clone-shaped fixture: the files the diff touches, committed on `main`, then a `work` branch.
  defp repo!(dir, files) do
    git!(dir, ~w(init -q -b main))
    for {path, body} <- files, do: put!(dir, path, body)
    git!(dir, ~w(add -A))
    git!(dir, ~w(commit -q --no-verify -m base))
    git!(dir, ~w(checkout -q -b work))
  end

  defp readonly(dir, actor),
    do: Gatehouse.Readonly.run(dir, actor: actor, base: "main", globs: globs())

  defp task_ledger(dir, actor) do
    Gatehouse.OpenSpec.TaskLedger.run(dir,
      actor: actor,
      base: "main",
      openspec_root: "openspec",
      tick_requires: tick_requires()
    )
  end

  defp spec_edit!(dir) do
    repo!(dir, %{"openspec/specs/gates/spec.md" => "# gates\n"})
    put!(dir, "openspec/specs/gates/spec.md", "# gates\n\nedited\n")
    git!(dir, ~w(add -A))
  end

  @tag scenario: "verification/FR-1337/S1"
  test "an agent's spec edit is refused at commit", %{tmp_dir: dir} do
    assert "openspec/specs/**" in globs()
    assert "openspec/changes/*/contract.yaml" in globs()
    assert "openspec/principles.md" in globs()
    assert "packages/gatehouse_openspec/priv/openspec/principles.md" in globs()

    spec_edit!(dir)

    assert {:error, text} = readonly(dir, :agent)
    assert text =~ "openspec/specs/gates/spec.md: modified against main"
    assert text =~ ~s(`readonly:` holds "openspec/specs/**")
  end

  @tag scenario: "verification/FR-1337/S2"
  test "a person's spec edit is reported", %{tmp_dir: dir} do
    spec_edit!(dir)

    assert {:warned, text} = readonly(dir, :person)
    assert text =~ "openspec/specs/gates/spec.md"
  end

  @tag scenario: "verification/FR-1337/S3"
  test "a tick without its evidence lines is refused", %{tmp_dir: dir} do
    assert tick_requires() == ["Fault-injection:", "Caught-by:"]

    repo!(dir, %{
      "openspec/changes/c/.openspec.yaml" => "status: in-progress\n",
      "openspec/changes/c/tasks.md" => "## 1. Work\n\n- [ ] 1.1 Change the code\n"
    })

    put!(dir, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [x] 1.1 Change the code\n")
    git!(dir, ~w(add -A))

    assert {:error, text} = task_ledger(dir, :agent)
    assert text =~ "task 1.1 is ticked without a `Fault-injection:` line"
    assert text =~ "task 1.1 is ticked without a `Caught-by:` line"
  end
end
