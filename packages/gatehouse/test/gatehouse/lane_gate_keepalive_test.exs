defmodule Gatehouse.LaneGateKeepaliveTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1405, every ssh gatehouse opens to lagrange-lane-gate (the precommit offload, the remote
  # seat's report, heavy verbs and runs) keeps the session alive, so a silent host ends the call within a minute

  import Gatehouse.HeavyQueueFixture
  import Gatehouse.HeavySeatsFixture, only: [two_seats: 1, log: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
  @label "mix gatehouse.run precommit"
  @keepalive ["ServerAliveInterval=15", "ServerAliveCountMax=4"]

  # The loop host's `ssh`: records its arguments one per line and a blank line after them, reads the bundle,
  # prints the seat line for the lane's tree and exits STUB_STATUS.
  @offload_ssh ~S"""
  #!/bin/sh
  printf '%s\n' "$@" "" >> "$STUB_ARGS"
  cat > /dev/null
  echo "lane-gate: seat 1 of demo runs tree $STUB_TREE in lagrange-runs.slice as u"
  exit "${STUB_STATUS:-0}"
  """

  # Records the arguments of each call like the offload's stub, then answers as the seats fixture's `ssh`.
  defp record_seat_ssh(%{bin: bin, dir: dir}) do
    File.rename!(Path.join(bin, "ssh"), Path.join(bin, "ssh-seat"))

    File.write!(Path.join(bin, "ssh"), """
    #!/bin/bash
    printf '%s\\n' "$@" "" >> #{dir}/ssh-args
    exec #{bin}/ssh-seat "$@"
    """)

    File.chmod!(Path.join(bin, "ssh"), 0o755)
  end

  # Each recorded call's arguments.
  defp recorded(path) do
    case File.read(path) do
      {:ok, text} -> text |> String.split("\n\n", trim: true) |> Enum.map(&String.split(&1, "\n"))
      {:error, _} -> []
    end
  end

  defp keepalive?(args), do: Enum.all?(@keepalive, &(&1 in args))

  defp greens(kind, seconds), do: for(_ <- 1..5, do: {kind, seconds, 0})

  # The local seat's log of `id` once it holds the route line, polled every half second.
  defp route(local, id, tries) do
    log = log(local, id)

    cond do
      log =~ "-> " ->
        log

      tries == 0 ->
        flunk("no route line in the log:\n" <> log)

      true ->
        Process.sleep(500)
        route(local, id, tries - 1)
    end
  end

  defp git(args, cd) do
    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  # A lane whose `server` remote holds its one commit, with `edit.txt` changed and not committed, and a stub
  # `ssh` on its PATH; the environment of a precommit run in it.
  defp offload_lane(dir) do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    bin = Path.join(dir, "bin")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(Path.join(lane, ".gatehouse.exs"), """
    [handback: [host: "loop@host", path: "/home/loop/prepush/demo", remote: "server"]]
    """)

    File.write!(Path.join(lane, "edit.txt"), "committed\n")
    git(~w(add .gatehouse.exs edit.txt), lane)
    git(~w(commit -q -m base), lane)
    git(["remote", "add", "server", mirror], lane)
    git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")

    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @offload_ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.heavy_port())},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_GATE_SLOTS", "1"},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_LOCAL_ONLY", nil},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_ARGS", Path.join(dir, "ssh-args")},
      {"STUB_TREE", Gatehouse.Gates.tree_hash(lane)},
      {"PATH", bin <> ":" <> System.get_env("PATH")}
    ]

    %{lane: lane, env: env, dir: dir}
  end

  # A precommit as the alias runs it under a one-minute load over the ceiling, so it moves to the host at once;
  # its lines and exit status.
  defp offload(context, env \\ []) do
    body = """
    Code.require_file(#{inspect(@source)})
    Gatehouse.GateSlot.hold(#{inspect(@label)}, fn -> IO.puts("local run") end,
      offload: true, load: fn -> 9.5 end, cores: 4)
    """

    {out, status} =
      System.cmd("elixir", ["-e", body],
        cd: context.lane,
        env: context.env ++ env,
        stderr_to_stdout: true
      )

    {String.split(out, "\n", trim: true), status}
  end

  describe "testing/FR-1405/S1" do
    @describetag scenario: "testing/FR-1405/S1"

    test "the precommit offload keeps the session alive", %{tmp_dir: dir} do
      context = offload_lane(dir)

      {lines, status} = offload(context)

      assert status == 0, Enum.join(lines, "\n")
      assert [args] = recorded(Path.join(dir, "ssh-args"))
      assert "lagrange-lane-gate" in args, inspect(args)
      assert keepalive?(args), inspect(args)
    end

    test "the remote seat keeps the session alive for its report, heavy verbs and prepush run", %{
      tmp_dir: dir
    } do
      {out, status} = remote_prepush(dir)

      assert status == 0, out
      assert out =~ "remote-out prepush", out
      calls = recorded(Path.join(dir, "ssh-args"))
      assert Enum.any?(calls, &("heavy" in &1 and "seat" in &1)), inspect(calls)
      assert Enum.any?(calls, &("prepush" in &1)), inspect(calls)

      for args <- calls, do: assert(keepalive?(args), inspect(args))
    end
  end

  describe "testing/FR-1405/S2" do
    @describetag scenario: "testing/FR-1405/S2"

    test "an offload whose ssh exits 255 after the seat line names the lost host and records no pass",
         %{tmp_dir: dir} do
      context = offload_lane(dir)
      tree = Gatehouse.Gates.tree_hash(context.lane)

      {lines, status} = offload(context, [{"STUB_STATUS", "255"}])
      out = Enum.join(lines, "\n")

      # testing/FR-1616: the host is asked once more, then the run overflows here.
      assert status == 0, out
      assert Enum.count(lines, &(&1 =~ "lane-gate: seat 1 of demo runs tree #{tree}")) == 2, out
      assert Enum.any?(lines, &(&1 =~ "loop@host lost the connection after the run started")), out
      assert List.last(lines) =~ "local run", out
      refute out =~ "precommit: passed", out
      assert Gatehouse.Verdicts.fetch(context.lane, tree, "precommit") == nil
    end

    test "a remote prepush whose ssh exits 255 after the seat line names the lost host", %{
      tmp_dir: dir
    } do
      File.write!(Path.join(dir, "remote-exit"), "255\n")

      {out, status} = remote_prepush(dir, fn -> release(assert_started("mix prepush")) end)

      assert status == 0, out
      assert out =~ "remote-out prepush", out
      assert out =~ ~r/dev1 \(dev1\) lost the connection/, out
      assert out =~ "dev1 lost the connection twice; overflow, it runs here", out
    end
  end

  # A `mix prepush` the local seat routes to dev1, which takes 100 s to its 5000 s, with every `ssh` call's
  # arguments recorded; the output and exit of `heavy wait`.
  defp remote_prepush(dir, local_run \\ fn -> :ok end) do
    %{local: local, remote: remote} = seats = two_seats(dir)
    record_seat_ssh(seats)
    history(local, greens("prepush", 5000) ++ greens("transport", 1))
    history(remote, greens("prepush", 100))

    {out, 0} = heavy(local, ["enqueue", "--", "mix", "prepush"])
    id = out |> String.split("\n", trim: true) |> List.last() |> String.trim()
    assert route(local, id, 120) =~ "-> dev1"
    waiter = Task.async(fn -> heavy(local, ["wait", id]) end)
    local_run.()
    Task.await(waiter, 150_000)
  end
end
