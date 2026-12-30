# protects: deployment/FR-1939, the lane-gate claim lock removes a stale lock only when it still names the dead pid
# its waiter read, a claimer whose lock vanished before its pid landed claims again instead of ending with exit 1,
# and a dead claimer's lock is taken over; deployment/FR-2636, a waiter backs off from 0.1 s to 2 s with jitter
defmodule LagrangeHost.LoopHostLaneGateClaimLockTest do
  use ExUnit.Case, async: true

  @moduletag :flock
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@localhost"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@localhost"},
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"}
  ]

  # `mkdir` removes the claim lock right after creating it once, while STUB_DROP_CLAIM names a mark not yet written:
  # another waiter removed the fresh lock before its pid landed. `tr` fed the dead pid STUB_DEAD_PID writes
  # STUB_LIVE_PID into the claim lock once: another waiter removed the stale lock and a live claimer took it after
  # the entry read the dead pid.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && exit 0
    echo "mix $*" >> "$STUB_LOG"
    printf '...\nFinished in 0.1 seconds (0.1s async, 0.0s sync)\n3 tests, 0 failures\n'
    """,
    "mkdir" => ~S"""
    #!/bin/sh
    /bin/mkdir "$@" || exit $?
    for a in "$@"; do
      case "$a" in
        */lane-gate-demo-claim.lock)
          if [ -n "${STUB_DROP_CLAIM:-}" ] && [ ! -e "$STUB_DROP_CLAIM" ]; then
            : > "$STUB_DROP_CLAIM"
            rm -rf "$a"
          fi ;;
      esac
    done
    exit 0
    """,
    "tr" => ~S"""
    #!/bin/sh
    in="$(cat; echo .)"
    in="${in%.}"
    if [ -n "${STUB_DEAD_PID:-}" ] && [ ! -e "$STUB_CLAIM.swapped" ] &&
      [ "$(printf %s "$in" | /usr/bin/tr -d '[:space:]')" = "$STUB_DEAD_PID" ]; then
      echo "$STUB_LIVE_PID" > "$STUB_CLAIM/pid"
      : > "$STUB_CLAIM.swapped"
    fi
    printf %s "$in" | /usr/bin/tr "$@"
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
      esac
      shift
    done
    exec "$@"
    """,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    exec "$@"
    """
  }

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    work = Path.join(dir, "work")
    File.mkdir_p!(Path.join(work, "test"))
    File.write!(Path.join(work, "test/ok_test.exs"), "x\n")

    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "mirror.git")])
    git(dir, ["clone", "-q", Path.join(dir, "mirror.git"), Path.join(dir, "clone")])
    File.write!(Path.join(work, "test/new_test.exs"), "y\n")
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "two"])
    git(dir, ["-C", work, "bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~1..main"])

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{logs(dir)}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    """)

    File.mkdir_p!(logs(dir))
    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stub.log"), "")
    :ok
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    out
  end

  defp logs(dir), do: Path.join(dir, "logs")
  defp claim(dir), do: Path.join(logs(dir), "lane-gate-demo-claim.lock")
  defp ran(dir), do: File.read!(Path.join(dir, "stub.log"))

  defp gate(dir, extra \\ []) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|exec bash "$0" demo files:test/ok_test.exs < "$1"|,
        @gate,
        Path.join(dir, "b.bundle")
      ],
      stderr_to_stdout: true,
      env:
        @git_env ++
          [
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "stub.log")},
            {"XDG_STATE_HOME", Path.join(dir, "state")},
            {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"MIX_DEPS_PATH", nil},
            {"MIX_ENV", nil}
          ] ++ extra
    )
  end

  # A pid that existed and has ended.
  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", ~S|sh -c 'echo $$'|])
    String.trim(pid)
  end

  defp stale_claim(dir) do
    pid = dead_pid()
    File.mkdir_p!(claim(dir))
    File.write!(Path.join(claim(dir), "pid"), pid <> "\n")
    pid
  end

  defp wait_for(fun, tries \\ 300) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("the condition never held")
      true -> Process.sleep(100) && wait_for(fun, tries - 1)
    end
  end

  @tag scenario: "deployment/FR-1939/S1"
  test "a lock removed before its pid was written is claimed again", %{tmp_dir: dir} do
    mark = Path.join(dir, "dropped")
    {out, status} = gate(dir, [{"STUB_DROP_CLAIM", mark}])

    assert File.exists?(mark)
    refute out =~ "No such file or directory", out
    assert status == 0, out
    assert out =~ ~r/^lane-gate: seat 1 of demo runs tree [0-9a-f]+ /m, out
    assert ran(dir) =~ "mix test test/ok_test.exs", out
    refute File.exists?(claim(dir))
  end

  @tag scenario: "deployment/FR-1939/S2"
  test "a stale removal spares a lock taken after the dead pid was read", %{tmp_dir: dir} do
    dead = stale_claim(dir)
    live = Port.open({:spawn_executable, "/bin/sleep"}, [:binary, args: ["60"]])
    {:os_pid, live_pid} = Port.info(live, :os_pid)
    live_pid = Integer.to_string(live_pid)

    entry =
      Task.async(fn ->
        gate(dir, [
          {"STUB_DEAD_PID", dead},
          {"STUB_LIVE_PID", live_pid},
          {"STUB_CLAIM", claim(dir)}
        ])
      end)

    wait_for(fn -> File.exists?(claim(dir) <> ".swapped") end)
    Process.sleep(2_000)

    assert File.read(Path.join(claim(dir), "pid")) == {:ok, live_pid <> "\n"}
    assert ran(dir) == ""

    {_, 0} = System.cmd("kill", [live_pid])
    {out, status} = Task.await(entry, 60_000)

    assert status == 0, out
    assert ran(dir) =~ "mix test test/ok_test.exs", out
    refute File.exists?(claim(dir))
  end

  @tag scenario: "deployment/FR-1939/S3"
  test "the lock of a dead claimer is taken over", %{tmp_dir: dir} do
    stale_claim(dir)
    {out, status} = gate(dir)

    assert status == 0, out
    assert ran(dir) =~ "mix test test/ok_test.exs", out
    refute File.exists?(claim(dir))
  end

  # `sleep` logs each nap taken while the claim lock names STUB_LIVE_PID.
  @sleep ~S"""
  #!/bin/sh
  if [ "$(cat "$STUB_CLAIM/pid" 2>/dev/null)" = "$STUB_LIVE_PID" ]; then echo "$1" >> "$STUB_NAPS"; fi
  exec /bin/sleep "$@"
  """

  @tag scenario: "deployment/FR-2636/S1"
  test "a waiter on a held lock naps longer each try", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "bin/sleep"), @sleep)
    File.chmod!(Path.join(dir, "bin/sleep"), 0o755)
    live = Port.open({:spawn_executable, "/bin/sleep"}, [:binary, args: ["60"]])
    {:os_pid, live_pid} = Port.info(live, :os_pid)
    live_pid = Integer.to_string(live_pid)
    File.mkdir_p!(claim(dir))
    File.write!(Path.join(claim(dir), "pid"), live_pid <> "\n")
    naps = Path.join(dir, "naps")

    entry =
      Task.async(fn ->
        gate(dir, [
          {"STUB_LIVE_PID", live_pid},
          {"STUB_CLAIM", claim(dir)},
          {"STUB_NAPS", naps}
        ])
      end)

    Process.sleep(6_000)
    {_, 0} = System.cmd("kill", [live_pid])
    {out, status} = Task.await(entry, 60_000)

    assert status == 0, out
    assert ran(dir) =~ "mix test test/ok_test.exs", out

    taken =
      naps |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&String.to_float/1)

    assert length(taken) in 2..10, inspect(taken)
    assert hd(taken) < 0.2
    assert Enum.all?(taken, &(&1 <= 3.0)), inspect(taken)

    for [a, b] <- Enum.chunk_every(taken, 2, 1, :discard),
        a < 2.0,
        do: assert(b > a, inspect(taken))
  end
end
