# protects: coding-loop/FR-1935 the turn-waits hook refuses a coder's loop
# tool, converge, remote shell and dependency fetch with a one-line reason
# naming what to do instead, and passes the same words inside arguments.
defmodule Lagrange.Loop.PlatformOnlyRulesTest do
  use ExUnit.Case, async: true

  @hook Path.expand("../../../priv/hooks/turn-waits.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Runs the hook on a Bash call's PreToolUse input: {exit status, stderr}.
  defp run(dir, command) do
    file = Path.join(dir, "input-#{System.unique_integer([:positive])}.json")

    File.write!(
      file,
      JSON.encode!(%{
        "hook_event_name" => "PreToolUse",
        "tool_name" => "Bash",
        "tool_input" => %{"command" => command}
      })
    )

    err = Path.join(dir, "err-#{System.unique_integer([:positive])}")

    {_, status} =
      System.cmd("bash", ["-c", ~s("$0" < "$1" > /dev/null 2> "$2"), @hook, file, err])

    {status, File.read!(err)}
  end

  @tag scenario: "coding-loop/FR-1935/S1"
  test "a loop tool, a converge, a remote shell and a dependency fetch are refused with what to do instead",
       %{tmp_dir: dir} do
    for {command, rule, instead} <- [
          {"mix lagrange.loop rehearse c", "loop-tool", "closing note"},
          {"cd /wt && MIX_ENV=test mix lagrange.loop status", "loop-tool", "closing note"},
          {"mix host.converge 130", "converge", "closing note's `next`"},
          {"ansible-playbook site.yml", "converge", "closing note's `next`"},
          {"ssh gate@178.172.172.255 lagrange-lane-gate lagrange precommit", "ssh",
           "mix lagrange.focus"},
          {"scp a host:/tmp/", "ssh", "environment fault"},
          {"cd /wt && mix deps.get", "deps-get", "runner refetches"},
          {"mix deps.update ash", "deps-get", "environment fault"}
        ] do
      assert {2, err} = run(dir, command), command
      assert [line] = String.split(err, "\n", trim: true)
      assert String.starts_with?(line, "turn-waits: #{rule} refused. Instead: "), line
      assert line =~ instead
    end
  end

  @tag scenario: "coding-loop/FR-1935/S2"
  test "the same words inside arguments, quotes and other commands pass", %{tmp_dir: dir} do
    for command <- [
          "grep -n 'mix lagrange.loop' lib/a.ex",
          "git -C /wt log --grep deps.get",
          ~s(echo "ssh is the platform's"),
          "mix lagrange.focus test/a_test.exs",
          "mix deps.tree",
          "git -C /wt diff -- lib/ssh_keys.ex"
        ] do
      assert {0, ""} = run(dir, command), command
    end
  end
end
