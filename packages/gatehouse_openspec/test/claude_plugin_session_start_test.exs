defmodule Gatehouse.OpenSpec.ClaudePluginSessionStartTest do
  use ExUnit.Case, async: true

  @package Path.expand("..", __DIR__)
  @plugin Path.join(@package, "priv/claude_plugin")
  @script Path.join(@plugin, "scripts/session-start.sh")

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s %s\\n' "$(basename "$PWD")" "$*" >> "#{dir}/mix.log"
    if [ "$1" = deps.get ]; then
      [ "${STUB_FAIL:-}" = deps.get ] && { echo 'could not reach hex.pm'; exit 1; }
      mkdir -p deps/dep_a
    fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    File.write!(Path.join(main, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(main, "mix.exs"), "")
    File.write!(Path.join(main, "mix.lock"), "%{}\n")
    File.write!(Path.join(main, ".gitignore"), "deps/\n_build/\n")
    git(main, ["init", "-q"])
    git(main, ["add", "-A"])
    git(main, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])

    worktree = Path.join(dir, "wt")
    git(main, ["worktree", "add", "-q", worktree])

    {:ok, bin: bin, main: main, worktree: worktree, log: Path.join(dir, "mix.log")}
  end

  defp session(ctx, cwd, env \\ []) do
    input = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input, JSON.encode!(%{hook_event_name: "SessionStart", cwd: cwd}))

    System.shell("#{@script} < #{input}",
      env:
        [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"CLAUDE_PROJECT_DIR", ctx.main}] ++
          env
    )
  end

  defp context(""), do: nil
  defp context(out), do: JSON.decode!(out)["hookSpecificOutput"]["additionalContext"]

  defp git(dir, args) do
    {out, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, out
    out
  end

  test "testing/FR-1003/S1 a fresh linked worktree is prepared, not the main checkout", ctx do
    assert {_, 0} = session(ctx, Path.join(ctx.worktree, "lib"))

    assert File.dir?(Path.join(ctx.worktree, "deps/dep_a"))

    assert File.read!(ctx.log) ==
             "wt deps.get\nwt compile\nwt gatehouse.githooks\n"

    refute File.exists?(Path.join(ctx.main, "deps"))
    assert git(ctx.main, ["status", "--porcelain"]) == ""
  end

  test "testing/FR-1003/S2 a failed deps.get starts the session and names it", ctx do
    assert {out, 0} = session(ctx, ctx.worktree, [{"STUB_FAIL", "deps.get"}])

    text = context(out)
    assert text =~ ctx.worktree
    assert text =~ "mix deps.get"
    assert text =~ "could not reach hex.pm"
    assert File.read!(ctx.log) == "wt deps.get\n"
  end

  test "testing/FR-1003/S4 the session entry ends the hook at five minutes" do
    hooks = JSON.decode!(File.read!(Path.join(@plugin, "hooks/hooks.json")))["hooks"]

    assert [%{"hooks" => [entry]}] = hooks["SessionStart"]
    assert entry["command"] == "${CLAUDE_PLUGIN_ROOT}/priv/claude_plugin/scripts/session-start.sh"
    assert entry["timeout"] == 300
  end
end
