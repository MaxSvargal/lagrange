defmodule Gatehouse.SignalTest do
  # protects: a group signal reaches that one group through the shell builtin, never pid 1, 0, a negative one or the caller's own group
  use ExUnit.Case, async: true

  alias Gatehouse.Signal

  @own 7_000_000

  test "a group below 2, a negative one or text that is no number names nothing" do
    for group <- ["", "\n", "0", "1", "-1", "-5", "12x", "abc", "1 2", 0, 1, -1, nil, 2.5] do
      assert Signal.command(group, "TERM", @own) == :refuse, inspect(group)
    end
  end

  test "the caller's own group is never signalled" do
    assert Signal.command(@own, "TERM", @own) == :refuse
    assert Signal.command("#{@own}\n", "KILL", @own) == :refuse
  end

  test "a signal name outside the list names nothing" do
    for signal <- ["9", "-TERM", "SIGTERM", "TERM; true", ""] do
      assert Signal.command(4242, signal, @own) == :refuse, inspect(signal)
    end
  end

  test "a group goes to the shell builtin as a positional argument, never to a kill binary" do
    # procps-ng 4.0.4 /usr/bin/kill turns `-TERM -<pgid>` into kill(-1, SIGTERM).
    assert {:ok, {"/bin/sh", ["-c", script, "sh", "TERM", "4242"]}} =
             Signal.command("4242\n", "TERM", @own)

    assert script == ~S(kill -s "$1" -- "-$2")

    assert Signal.command(2, "KILL", @own) ==
             {:ok, {"/bin/sh", ["-c", script, "sh", "KILL", "2"]}}
  end

  test "a signal to a group ends every process in it and nothing outside it" do
    target = start_group()
    decoy = start_group()
    on_exit(fn -> for g <- [target, decoy], do: Signal.group(g.leader, "KILL") end)

    assert Signal.group(target.leader, "TERM") == :ok

    # The member holds the port's stdout, and a port reports its exit status
    # only at end of file, so the status means the leader and the member
    # have both exited.
    port = target.port
    assert_receive {^port, {:exit_status, _}}, 5_000

    port = decoy.port
    refute_received {^port, {:exit_status, _}}
    assert alive?(decoy.leader)
    assert alive?(decoy.member)
  end

  # A perl that leads a group of its own and forks one member into it; both
  # then sleep. macOS has no setsid binary, perl is on both hosts.
  defp start_group do
    script =
      ~S'$| = 1; setpgrp(0, 0); my $c = fork(); if ($c == 0) { exec "sleep", "60" } print getpgrp(), " $$ $c\n"; exec "sleep", "60"'

    port =
      Port.open({:spawn_executable, System.find_executable("perl")}, [
        :binary,
        :exit_status,
        {:line, 256},
        args: ["-e", script]
      ])

    assert_receive {^port, {:data, {:eol, line}}}, 5_000
    [pgid, leader, member] = line |> String.split() |> Enum.map(&String.to_integer/1)
    assert pgid == leader
    assert group_of(member) == leader
    %{port: port, leader: leader, member: member}
  end

  defp group_of(pid) do
    {out, 0} = System.cmd("ps", ["-o", "pgid=", "-p", to_string(pid)])
    out |> String.trim() |> String.to_integer()
  end

  # A zombie still answers `kill -0`, so the state column decides.
  defp alive?(pid) do
    case System.cmd("ps", ["-o", "stat=", "-p", to_string(pid)], stderr_to_stdout: true) do
      {stat, 0} -> not String.starts_with?(String.trim(stat), "Z")
      _ -> false
    end
  end
end
