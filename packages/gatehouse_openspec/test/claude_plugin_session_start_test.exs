defmodule Gatehouse.OpenSpec.ClaudePluginSessionStartTest do
  @moduledoc """
  The plugin's `SessionStart` hook prepares the checkout it opens in once per
  `mix.lock`, in the gates' env (`testing/FR-1003`). The `mix` stub logs each
  command's checkout, env and arguments.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1003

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
    printf '%s %s %s\\n' "$(basename "$PWD")" "${MIX_ENV:-none}" "$*" >> "#{dir}/mix.log"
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
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"CLAUDE_PROJECT_DIR", ctx.main},
          {"MIX_ENV", nil}
        ] ++ env
    )
  end

  defp lock_hash(checkout) do
    :crypto.hash(:sha256, File.read!(Path.join(checkout, "mix.lock")))
    |> Base.encode16(case: :lower)
  end

  defp stamp!(checkout, text) do
    File.mkdir_p!(Path.join(checkout, "_build"))
    File.write!(Path.join(checkout, "_build/gatehouse_prepared"), text)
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
             "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"

    refute File.exists?(Path.join(ctx.main, "deps"))
    assert git(ctx.main, ["status", "--porcelain"]) == ""
  end

  test "testing/FR-1003/S2 a failed deps.get starts the session and names it", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps/dep_a"))
    assert {out, 0} = session(ctx, ctx.worktree, [{"STUB_FAIL", "deps.get"}])

    text = context(out)
    assert text =~ ctx.worktree
    assert text =~ "mix deps.get"
    assert text =~ "could not reach hex.pm"
    assert File.read!(ctx.log) == "wt test deps.get\n"

    assert {_, 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) ==
             "wt test deps.get\n" <>
               "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"
  end

  test "testing/FR-1003/S4 the session entry ends the hook at five minutes" do
    hooks = JSON.decode!(File.read!(Path.join(@plugin, "hooks/hooks.json")))["hooks"]

    assert [%{"hooks" => [entry]}] = hooks["SessionStart"]
    assert entry["command"] == "${CLAUDE_PLUGIN_ROOT}/priv/claude_plugin/scripts/session-start.sh"
    assert entry["timeout"] == 300
  end

  test "testing/FR-1003/S5 a prepared checkout runs only gatehouse.githooks", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test\n")

    assert {"", 0} = session(ctx, ctx.worktree)
    assert File.read!(ctx.log) == "wt test gatehouse.githooks\n"
  end

  test "testing/FR-1003/S6 a changed lock prepares again and stamps the new lock", ctx do
    File.mkdir_p!(Path.join(ctx.worktree, "deps"))
    stamp!(ctx.worktree, lock_hash(ctx.worktree) <> " test\n")
    File.write!(Path.join(ctx.worktree, "mix.lock"), ~s(%{"oban": {:hex, :oban, "2.20.1"}}\n))

    assert {"", 0} = session(ctx, ctx.worktree)

    assert File.read!(ctx.log) ==
             "wt test deps.get\nwt test compile\nwt test gatehouse.githooks\n"

    assert File.read!(Path.join(ctx.worktree, "_build/gatehouse_prepared")) ==
             lock_hash(ctx.worktree) <> " test\n"
  end

  test "testing/FR-1003/S7 the hook compiles in the env the gates use and in no other", ctx do
    assert {_, 0} = session(ctx, ctx.worktree)

    envs =
      for line <- String.split(File.read!(ctx.log), "\n", trim: true),
          do: Enum.at(String.split(line), 1)

    assert "wt test compile" in String.split(File.read!(ctx.log), "\n")
    assert Enum.uniq(envs) == ["test"]
  end
end
