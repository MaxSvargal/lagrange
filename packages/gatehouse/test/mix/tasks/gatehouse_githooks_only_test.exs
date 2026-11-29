# protects: verification/FR-1425 mix gatehouse.githooks --only commit-msg installs the message hooks and no pre-push
defmodule Mix.Tasks.Gatehouse.GithooksOnlyTest do
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  defp git(dir, args), do: System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  setup %{tmp_dir: root} do
    {_, 0} = git(root, ["init", "-q", "-b", "main"])
    {_, 0} = git(root, ["config", "user.email", "t@example.invalid"])
    {_, 0} = git(root, ["config", "user.name", "T"])
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(text: [cyrillic: :forbid]))
    {_, 0} = git(root, ["add", "-A"])
    :ok
  end

  defp run_task(root, args) do
    Mix.Task.reenable("gatehouse.githooks")
    Gatehouse.Config.with_scoped(:root, root, fn -> Mix.Task.run("gatehouse.githooks", args) end)
  end

  @tag scenario: "verification/FR-1425/S1"
  test "--only commit-msg sets a hooks path with the message hooks and no pre-push", %{
    tmp_dir: root
  } do
    run_task(root, ["--only", "commit-msg"])

    {path, 0} = git(root, ["config", "core.hooksPath"])
    dir = Path.expand(String.trim(path), root)
    assert Path.basename(dir) == "commit-msg-only"
    assert File.exists?(Path.join(dir, "commit-msg"))
    refute File.exists?(Path.join(dir, "pre-push"))
    refute File.exists?(Path.join(dir, "pre-commit"))
  end

  @tag scenario: "verification/FR-1425/S2"
  test "a commit with Cyrillic in a person trailer is refused, an English one lands", %{
    tmp_dir: root
  } do
    run_task(root, ["--only", "commit-msg"])

    {out, status} =
      git(root, ["commit", "-q", "--allow-empty", "-m", "Approve x\n\nPerson: " <> @russian])

    assert status != 0
    assert out =~ "Cyrillic on line 3"

    assert {_, 0} = git(root, ["commit", "-q", "--allow-empty", "-m", "Approve x\n\nPerson: Ann"])
  end

  @tag scenario: "verification/FR-1425/S3"
  test "an unknown --only value is refused and installs nothing", %{tmp_dir: root} do
    assert_raise Mix.Error, ~r/--only/, fn -> run_task(root, ["--only", "pre-push"]) end
    assert {_, 1} = git(root, ["config", "core.hooksPath"])
  end

  @tag scenario: "verification/FR-1425/S4"
  test "a later full install replaces the message-only path", %{tmp_dir: root} do
    run_task(root, ["--only", "commit-msg"])
    run_task(root, [])

    {path, 0} = git(root, ["config", "core.hooksPath"])
    assert Path.basename(String.trim(path)) == "githooks"
  end
end
