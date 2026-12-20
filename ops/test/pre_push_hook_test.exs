defmodule Ops.PrePushHookTest do
  @moduledoc "The repository's hooks are gatehouse's: a push to main reads the landing's precommit record, any other push runs the process check and refuses only a draft head on it, and no other hook directory exists (`testing/FR-1190`)."
  use ExUnit.Case, async: true
  # guards: packages/gatehouse/priv/githooks/pre-push

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @root Path.expand("../..", __DIR__)
  @hooks Path.join(@root, "packages/gatehouse/priv/githooks")
  @hook Path.join(@hooks, "pre-push")
  @zero String.duplicate("0", 40)
  @sha String.duplicate("a", 40)

  # Runs the hook on one pushed ref with a stub `mix` that fails the commands in `failing`.
  defp hook(repo, ref, local_sha, failing \\ []) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: repo)
    bin = Path.join(repo, "bin")
    calls = Path.join(repo, "mix.calls")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$*" >> #{calls}
    case " #{Enum.join(failing, " ")} " in *" $1 "*) exit 1 ;; esac
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    input = Path.join(repo, "stdin")
    File.write!(input, "refs/heads/x #{local_sha} #{ref} #{@zero}\n")

    {_out, code} =
      System.cmd("sh", ["-c", "sh #{@hook} origin url < #{input}"],
        cd: repo,
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
        stderr_to_stdout: true
      )

    calls =
      if File.exists?(calls),
        do: calls |> File.read!() |> String.split("\n", trim: true),
        else: []

    File.rm(Path.join(repo, "mix.calls"))
    {code, calls}
  end

  @tag scenario: "testing/FR-1190/S1"
  test "a push to main reads the precommit record and runs no suite", %{tmp_dir: repo} do
    trunk = ["gatehouse.passed precommit #{@sha}", "gatehouse.openspec.tree_check #{@sha}"]
    assert hook(repo, "refs/heads/main", @sha) == {0, trunk}
    assert hook(repo, "refs/heads/master", @sha) == {0, trunk}
  end

  @tag scenario: "testing/FR-1190/S2"
  test "a head with no record refuses main", %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/main", @sha, ["gatehouse.passed"]) ==
             {1, ["gatehouse.passed precommit #{@sha}"]}
  end

  @tag scenario: "gates/FR-1998/S1"
  test "a failed check on a branch push is printed and the push goes on", %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/feature", @sha, ["gatehouse.passed", "openspec.check"]) ==
             {0, ["gatehouse.passed openspec.check #{@sha}", "openspec.check"]}
  end

  @tag scenario: "gates/FR-1998/S2"
  test "a failed check on a draft push still refuses it", %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/draft/x", @sha, ["openspec.check"]) == {1, ["openspec.check"]}
  end

  @tag scenario: "testing/FR-1190/S3"
  test "setup points core.hooksPath at gatehouse's hooks and no other hook directory exists",
       %{tmp_dir: repo} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: repo)
    mix = File.read!(Path.join(@root, "mix.exs"))
    [_, path] = Regex.run(~r/"core\.hooksPath", "([^"]+)"/, mix)
    {_, 0} = System.cmd("git", ["config", "core.hooksPath", path], cd: repo)

    assert {"packages/gatehouse/priv/githooks\n", 0} =
             System.cmd("git", ["config", "core.hooksPath"], cd: repo)

    for name <- ~w(commit-msg pre-commit pre-push) do
      assert File.regular?(Path.join(@hooks, name)), "#{name} is missing from #{@hooks}"
    end

    refute File.exists?(Path.join(@root, ".githooks")),
           ".githooks/ still exists; a person removes it"
  end
end
