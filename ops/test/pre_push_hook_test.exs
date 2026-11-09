defmodule Ops.PrePushHookTest do
  @moduledoc "The repository's pre-push hook runs the process check for every push, precommit for main, and reads no prepush record (`testing/FR-1112`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir
  @hook Path.expand("../../.githooks/pre-push", __DIR__)
  @zero String.duplicate("0", 40)
  @sha String.duplicate("a", 40)

  # Runs the hook on one pushed ref with a stub `mix` that fails the commands in `failing`.
  defp hook(repo, ref, local_sha, failing \\ []) do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: repo)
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

  @tag scenario: "testing/FR-1112/S1"
  test "a push to main runs openspec.check --all, then precommit", %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/main", @sha) == {0, ["openspec.check --all", "precommit"]}
  end

  @tag scenario: "testing/FR-1112/S2"
  test "a failed check refuses the push and precommit does not run", %{tmp_dir: repo} do
    assert {1, ["openspec.check --all"]} = hook(repo, "refs/heads/main", @sha, ["openspec.check"])

    assert {1, ["openspec.check --all"]} =
             hook(repo, "refs/heads/feature", @sha, ["openspec.check"])
  end

  @tag scenario: "testing/FR-1112/S3"
  test "another branch and a deletion of main run no precommit, a red precommit refuses main",
       %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/feature", @sha) == {0, ["openspec.check --all"]}
    assert hook(repo, "refs/heads/main", @zero) == {0, ["openspec.check --all"]}

    assert hook(repo, "refs/heads/main", @sha, ["precommit"]) ==
             {1, ["openspec.check --all", "precommit"]}
  end
end
