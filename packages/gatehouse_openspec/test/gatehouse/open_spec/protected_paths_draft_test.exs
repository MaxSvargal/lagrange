defmodule Gatehouse.OpenSpec.ProtectedPathsDraftTest do
  @moduledoc """
  The plugin's Bash guard passes a write to a draft's `contract.yaml` and
  refuses one to an approved change's (`verification/FR-1342`), judging the
  status by the working tree and `HEAD`.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1342

  alias Gatehouse.OpenSpec.ProtectedPaths

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  setup %{tmp_dir: dir} do
    put!(dir, ".gatehouse.exs", ~s([readonly: ["openspec/changes/*/contract.yaml"]]\n))
    put!(dir, "openspec/changes/x/.openspec.yaml", "schema: lagrange\nstatus: draft\n")
    put!(dir, "openspec/changes/y/.openspec.yaml", "schema: lagrange\nstatus: approved\n")
    put!(dir, "openspec/changes/y/contract.yaml", "scenarios: []\n")
    git!(dir, ["init", "-q", "-b", "main"])
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    {:ok, root: dir}
  end

  defp run(command, cwd) do
    ProtectedPaths.hook(
      JSON.encode!(%{tool_name: "Bash", cwd: cwd, tool_input: %{command: command}})
    )
  end

  @tag scenario: "verification/FR-1342/S4"
  test "verification/FR-1342/S4 a draft's contract passes and an approved one's is refused",
       %{root: root} do
    assert {0, ""} = run("cat > openspec/changes/x/contract.yaml <<'EOF'\na\nEOF", root)
    assert {2, message} = run("echo a > openspec/changes/y/contract.yaml", root)
    assert message =~ "openspec/changes/y/contract.yaml"
  end

  test "a change moved back to draft in the working tree stays refused", %{root: root} do
    put!(root, "openspec/changes/y/.openspec.yaml", "schema: lagrange\nstatus: draft\n")

    assert {2, _} = run("echo a > openspec/changes/y/contract.yaml", root)
  end

  test "removing a directory that holds an approved contract stays refused", %{root: root} do
    put!(root, ".gatehouse.exs", ~s([readonly: ["openspec/changes/y/contract.yaml"]]\n))

    assert {2, _} = run("rm -r openspec/changes/y", root)
  end
end
