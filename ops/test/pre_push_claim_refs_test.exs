defmodule Ops.PrePushClaimRefsTest do
  @moduledoc "Gatehouse's pre-push hook checks no push of only claim refs (`testing/FR-1190/S4`)."
  use ExUnit.Case, async: true
  # guards: packages/gatehouse/priv/githooks/pre-push

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @hook Path.expand("../../packages/gatehouse/priv/githooks/pre-push", __DIR__)
  @line "refs/heads/x #{String.duplicate("a", 40)} ~s #{String.duplicate("0", 40)}\n"

  # Runs the hook on `refs` with a stub `mix` that logs its call and fails.
  defp hook(repo, refs) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: repo)
    bin = Path.join(repo, "bin")
    calls = Path.join(repo, "mix.calls")
    File.rm(calls)
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\necho \"$1\" >> #{calls}\nexit 1\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    File.write!(Path.join(repo, "stdin"), Enum.map(refs, &String.replace(@line, "~s", &1)))

    {_out, code} =
      System.cmd("sh", ["-c", "sh #{@hook} origin url < stdin"],
        cd: repo,
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
        stderr_to_stdout: true
      )

    {code, if(File.exists?(calls), do: File.read!(calls) |> String.split(), else: [])}
  end

  @tag scenario: "testing/FR-1190/S4"
  test "a push of only claim refs runs no check, a tag push does", %{tmp_dir: repo} do
    assert hook(repo, ["refs/ids/testing/FR-1"]) == {0, []}
    assert hook(repo, ["refs/ids/testing/FR-1", "refs/claims/x"]) == {0, []}

    assert hook(repo, ["refs/tags/v1"]) ==
             {1, ["gatehouse.passed", "openspec.check", "openspec.check"]}

    assert hook(repo, ["refs/claims/x", "refs/heads/y"]) ==
             {1, ["gatehouse.passed", "openspec.check", "openspec.check"]}
  end
end
