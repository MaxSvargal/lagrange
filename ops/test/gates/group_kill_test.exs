defmodule Ops.GroupKillGateTest do
  @moduledoc """
  procps-ng 4.0.4 `/usr/bin/kill -TERM -<pgid>` sends `kill(-1, SIGTERM)`:
  every process of the user ends, the developer's session with it. A
  process group is signalled only through `Gatehouse.Signal.group/2`, which
  runs the shell builtin. This fails the suite for any Elixir source that
  reaches a `kill` binary with a group target, names the binary by path,
  or runs `kill` through `:os.cmd`.
  """
  # guards: packages/* and ops, no process group is signalled through a kill binary, only through Gatehouse.Signal
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)
  @helper "packages/gatehouse/lib/gatehouse/signal.ex"

  # `System.cmd("kill", [...])` whose list holds `"--"`, a later element that
  # starts with `-` (a literal, an interpolation or a `"-" <>`), or a group
  # variable. The first element is the signal and may start with `-`.
  @kill_call ~r/System\.cmd\(\s*"kill"\s*,\s*\[(?<args>[^\]]*)\]/
  @group_arg ~r/"--"|,\s*"-|\b(group|groups|pgid|pgrp|gid)\b/
  @by_path ~r{"/(usr/)?bin/kill"}
  @os_cmd ~r/:os\.cmd\(\s*(~c)?['"]\s*kill\b/

  defp sources do
    for pattern <- [
          "packages/*/{lib,test,test_kit,priv}/**/*.{ex,exs}",
          "ops/*.exs",
          "ops/{lib,test}/**/*.{ex,exs}"
        ],
        path <- Path.wildcard(Path.join(@root, pattern)),
        rel = Path.relative_to(path, @root),
        rel != @helper,
        rel != "ops/test/gates/group_kill_test.exs",
        do: rel
  end

  defp offends?(text) do
    group_call? =
      @kill_call
      |> Regex.scan(text, capture: ["args"])
      |> Enum.any?(fn [args] -> args =~ @group_arg end)

    group_call? or text =~ @by_path or text =~ @os_cmd
  end

  test "no source signals a process group except through Gatehouse.Signal" do
    offenders = for rel <- sources(), offends?(File.read!(Path.join(@root, rel))), do: rel

    assert offenders == [],
           "signal a process group with Gatehouse.Signal.group/2, never a kill binary: #{inspect(offenders)}"
  end

  test "the gate sees each way to reach the kill binary with a group" do
    # The line that ended every dev1 process on 2026-11-07.
    assert offends?(~s|System.cmd("kill", ["-\#{signal}", group], stderr_to_stdout: true)|)
    assert offends?(~s|System.cmd("kill", ["-\#{signal}", "-\#{pid}"])|)
    assert offends?(~s|System.cmd("kill", ["-TERM", "--", "-" <> group])|)
    assert offends?(~s|System.cmd(\n  "kill",\n  ["-KILL", pgid])|)
    assert offends?(~s|System.cmd("/usr/bin/kill", ["-9", pid])|)
    assert offends?(~s|:os.cmd(~c"kill -TERM -\#{pid}")|)
    assert offends?(~s|:os.cmd('kill -9 \#{pid}')|)
  end

  test "a signal to one pid passes" do
    refute offends?(~s|System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true)|)
    refute offends?(~s|System.cmd("kill", ["-0", os_pid])|)
    refute offends?(~s|System.cmd("kill", ["-" <> name, to_string(os_pid)])|)
    refute offends?(~s|System.cmd("kill", ["-9" \| Enum.map(pids, &Integer.to_string/1)])|)
    refute offends?(~s|Gatehouse.Signal.group(pgid, "TERM")|)
  end
end
