defmodule Gatehouse.OpenSpec.ClaudePluginBusyWaitTest do
  @moduledoc """
  A session's `CLAUDE_ENV_FILE` carries a line that turns scheduler busy-wait
  off in the VMs its shells start (`testing/FR-1351`). The fixture is a
  checkout with a `mix` stub, as in `claude_plugin_kit_path_test.exs`; each
  case sources the written file in `bash -c` and prints `ERL_AFLAGS`.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1351, an agent session's VMs run with busy-wait off
  # guards: a line with no +sbwt guard doubling the words on a second source,
  # and a value computed in the hook losing the shell's own ERL_AFLAGS

  @script Path.expand("../priv/claude_plugin/scripts/session-start.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    File.write!(Path.join(repo, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(repo, "mix.lock"), "%{}\n")
    git(repo, ["init", "-b", "main", "-q"])
    git(repo, ["add", "-A"])
    git(repo, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])

    {:ok, bin: bin, repo: repo, env_file: Path.join(dir, "claude.env")}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end

  defp open_session(ctx, extra) do
    input = Path.join(ctx.tmp_dir, "input.json")
    File.write!(input, JSON.encode!(%{hook_event_name: "SessionStart", cwd: ctx.repo}))

    System.cmd("bash", ["-c", ~s("$0" < "$1"), @script, input],
      env:
        [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"ERL_AFLAGS", nil},
          {"CLAUDE_PROJECT_DIR", nil},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil}
        ] ++ extra,
      stderr_to_stdout: true
    )
  end

  # `ERL_AFLAGS` after a shell holding `aflags` sources the env file `times` times.
  defp sourced(ctx, aflags, times) do
    sources = String.duplicate(". \"$1\"\n", times)
    script = ~s(#{if aflags, do: "ERL_AFLAGS='#{aflags}'", else: "unset ERL_AFLAGS"}\n) <> sources

    {out, 0} =
      System.cmd("bash", [
        "-c",
        script <> ~s(printf %s "${ERL_AFLAGS-unset}"),
        "bash",
        ctx.env_file
      ])

    out
  end

  @tag scenario: "testing/FR-1351/S1"
  test "testing/FR-1351/S1 a session with no flags gets busy-wait off", ctx do
    assert {_, 0} = open_session(ctx, [{"CLAUDE_ENV_FILE", ctx.env_file}])

    flags = sourced(ctx, nil, 2)
    assert flags == Gatehouse.Budget.vm_flags(setting: :off)
    assert flags == "+sbwt none +sbwtdcpu none +sbwtdio none"
    refute flags =~ "+S "

    File.rm!(ctx.env_file)
    assert {_, 0} = open_session(ctx, [{"CLAUDE_ENV_FILE", nil}])
    refute File.exists?(ctx.env_file)
  end

  @tag scenario: "testing/FR-1351/S2"
  test "testing/FR-1351/S2 an operator's flags are kept and extended", ctx do
    assert {_, 0} = open_session(ctx, [{"CLAUDE_ENV_FILE", ctx.env_file}])

    assert sourced(ctx, "+S 4:4 +A 8", 1) ==
             "+S 4:4 +A 8 +sbwt none +sbwtdcpu none +sbwtdio none"
  end

  @tag scenario: "testing/FR-1351/S3"
  test "testing/FR-1351/S3 an operator's busy-wait choice wins", ctx do
    assert {_, 0} = open_session(ctx, [{"CLAUDE_ENV_FILE", ctx.env_file}])
    assert sourced(ctx, "+sbwt short", 1) == "+sbwt short"
  end
end
