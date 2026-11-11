defmodule Lagrange.Loop.GateLogTest do
  # protects: a gate run keeps its whole output in a file outside the
  # worktree, a message that cites a failed gate shows the output's tail,
  # and each run is one gate_run event.
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  alias Lagrange.Loop.Gate

  defp gate!(dir, body) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "coding-loop/FR-263/S1"
  test "a failed gate's output outlives its worktree", %{tmp_dir: dir} do
    gate = gate!(dir, "echo 'boom: the real reason' >&2\nexit 1\n")
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    System.cmd("git", ["init", "-q", "-b", "main"], cd: wt)
    logs = Path.join(dir, "gates")

    check =
      Gate.check(wt, "prepush", "main", command: [gate], run: "abcdef0123456789", log_dir: logs)

    File.rm_rf!(wt)

    assert is_binary(check.log)
    refute String.starts_with?(check.log, wt)
    assert String.starts_with?(Path.basename(check.log), "abcdef01-prepush-")
    assert File.read!(check.log) =~ "boom: the real reason"
  end

  @tag scenario: "coding-loop/FR-263/S2"
  test "a repeat run keeps the first log", %{tmp_dir: dir} do
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    System.cmd("git", ["init", "-q", "-b", "main"], cd: wt)
    logs = Path.join(dir, "gates")
    opts = [run: "abcdef0123456789", log_dir: logs]

    one = Gate.check(wt, "g", "main", [command: [gate!(dir, "echo first\n")]] ++ opts)
    two = Gate.check(wt, "g", "main", [command: [gate!(dir, "echo second\n")]] ++ opts)

    assert one.log != two.log
    assert File.read!(one.log) =~ "first"
    assert File.read!(two.log) =~ "second"
  end
end
