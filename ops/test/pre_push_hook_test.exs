defmodule Ops.PrePushHookTest do
  @moduledoc "The repository's pre-push hook runs the process check for every push and reads no prepush record (`testing/FR-1112`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir
  @hook Path.expand("../../.githooks/pre-push", __DIR__)
  @zero String.duplicate("0", 40)

  defp hook(repo, ref, status) do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: repo)
    bin = Path.join(repo, "bin")
    calls = Path.join(repo, "mix.calls")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\necho \"$*\" >> #{calls}\nexit #{status}\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    sha = String.duplicate("a", 40)
    input = Path.join(repo, "stdin")
    File.write!(input, "refs/heads/x #{sha} #{ref} #{@zero}\n")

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

    {code, calls}
  end

  @tag scenario: "testing/FR-1112/S1"
  test "a push to main runs openspec.check only", %{tmp_dir: repo} do
    assert hook(repo, "refs/heads/main", 0) == {0, ["openspec.check"]}
  end

  @tag scenario: "testing/FR-1112/S2"
  test "a failed check refuses a push to main and to another branch", %{tmp_dir: repo} do
    assert {1, ["openspec.check"]} = hook(repo, "refs/heads/main", 1)
    File.rm_rf!(Path.join(repo, "mix.calls"))
    assert {1, ["openspec.check"]} = hook(repo, "refs/heads/feature", 1)
  end
end
