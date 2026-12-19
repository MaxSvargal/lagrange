defmodule Gatehouse.OpenSpec.ClaudePlugin.ProtectedPathsReadOnlyTest do
  @moduledoc """
  The plugin's protected-path hook lets a read-only command through without
  starting mix, and still hands every other command to the guard
  (`verification/FR-1209`).
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1209 - a read-only command passes unparsed; a write still reaches the guard.

  @script Path.expand("../../priv/claude_plugin/scripts/protected-paths.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(Path.join(root, "openspec/specs"))
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([readonly: ["openspec/specs/**"]]\n))
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(bin, "mix"),
      "#!/bin/sh\ncat > /dev/null\necho \"$*\" >> \"$MIX_CALLS\"\n"
    )

    File.chmod!(Path.join(bin, "mix"), 0o755)
    %{root: root, bin: bin, calls: Path.join(dir, "calls")}
  end

  defp parsed?(ctx, command) do
    File.rm(ctx.calls)
    input = JSON.encode!(%{tool_name: "Bash", cwd: ctx.root, tool_input: %{command: command}})
    file = Path.join(ctx.root, "input.json")
    File.write!(file, input)

    {_out, 0} =
      System.cmd("bash", ["-c", ~s(bash "$0" < "$1"), @script, file],
        env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"MIX_CALLS", ctx.calls}],
        stderr_to_stdout: true
      )

    File.exists?(ctx.calls)
  end

  test "a read-only command passes without the guard", ctx do
    for command <- [
          "sed -n 1,40p lib/a.ex",
          ~S(grep -n "^- \[.\] 3.1" openspec/changes/x/tasks.md),
          "git grep -n 'a[0' -- lib",
          "cat lib/a.ex | head -n 5",
          "tail -n 20 /tmp/x.log",
          "ls -la openspec/specs",
          "wc -l lib/a.ex lib/b.ex"
        ] do
      refute parsed?(ctx, command), command
    end
  end

  test "a command that may write still reaches the guard", ctx do
    for command <- [
          "sed -n -i s/a/b/ openspec/specs/x.md",
          "sed -n 's/a/b/w openspec/specs/x.md' lib/a.ex",
          "cat lib/a.ex > openspec/specs/x.md",
          "grep -l x lib | sh",
          "cat lib/a.ex; rm openspec/specs/x.md",
          "ls && rm openspec/specs/x.md",
          "cat $(rm openspec/specs/x.md)",
          "git grep -O'rm -rf openspec' x",
          "cp lib/a.ex openspec/specs/x.md"
        ] do
      assert parsed?(ctx, command), command
    end
  end
end
