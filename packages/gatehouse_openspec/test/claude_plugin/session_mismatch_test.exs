defmodule Gatehouse.OpenSpec.ClaudePlugin.SessionMismatchTest do
  @moduledoc """
  A session whose project directory is another repository than the checkout
  it works in is told so at start, with both paths (`testing/FR-1035`). The
  checkout is prepared already, so the hook runs only the stubbed
  `mix gatehouse.githooks`.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1035

  @script Path.expand("../../priv/claude_plugin/scripts/session-start.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    checkout = Path.join(dir, "lagrange")
    File.mkdir_p!(checkout)
    File.write!(Path.join(checkout, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(checkout, "mix.lock"), "%{}\n")
    File.write!(Path.join(checkout, ".gitignore"), "deps/\n_build/\n")
    record!(checkout)
    prepared!(checkout)

    other = Path.join(dir, "other")
    File.mkdir_p!(other)
    File.write!(Path.join(other, "README"), "other\n")
    record!(other)

    worktree = Path.join(dir, "lane")
    git!(checkout, ["worktree", "add", "-q", worktree])
    prepared!(worktree)

    {:ok, bin: bin, checkout: checkout, other: other, worktree: worktree}
  end

  defp prepared!(checkout) do
    lock = :crypto.hash(:sha256, "%{}\n") |> Base.encode16(case: :lower)
    File.mkdir_p!(Path.join(checkout, "deps"))
    File.mkdir_p!(Path.join(checkout, "_build"))

    File.write!(
      Path.join(checkout, "_build/gatehouse_prepared"),
      lock <> " test deps.get,compile,gatehouse.githooks\n"
    )
  end

  defp record!(dir) do
    git!(dir, ["init", "-b", "main", "-q"])
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp start(ctx, project, cwd) do
    input = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input, JSON.encode!(%{hook_event_name: "SessionStart", cwd: cwd}))

    {out, 0} =
      System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, input],
        env: [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"CLAUDE_PROJECT_DIR", project}
        ]
      )

    if out == "", do: nil, else: JSON.decode!(out)["hookSpecificOutput"]["additionalContext"]
  end

  @tag scenario: "testing/FR-1035/S2"
  test "testing/FR-1035/S2 another repository's session names both paths and the inactive hooks",
       ctx do
    text = start(ctx, ctx.other, ctx.worktree)

    assert text =~ ctx.other
    assert text =~ ctx.worktree
    assert text =~ "hooks are not active"
  end

  test "a session of the same repository, in a linked worktree, is told nothing", ctx do
    assert start(ctx, ctx.checkout, ctx.worktree) == nil
  end

  test "a session in its own project is told nothing", ctx do
    assert start(ctx, ctx.checkout, ctx.checkout) == nil
  end
end
