# protects: a seat whose clone cannot be reset never fails a run: read-only untracked trees are made writable before the
# reset, and a seat whose reset still fails is reported once and the run takes the next free seat
defmodule LagrangeHost.LoopHostLaneGateResetTest do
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

  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && { echo "Resolving Hex dependencies"; exit 0; }
    echo "mix $* in ${PWD##*/}" >> "$STUB_LOG"
    printf '...\nFinished in 0.1 seconds (0.1s async, 0.0s sync)\n3 tests, 0 failures\n'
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

    for clone <- ["clone", "clone-2"] do
      git(dir, ["clone", "-q", Path.join(dir, "mirror.git"), Path.join(dir, clone)])
      File.mkdir_p!(Path.join(dir, clone <> "/deps"))
    end

    File.write!(Path.join(work, "test/new_test.exs"), "y\n")
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "two"])
    git(dir, ["-C", work, "bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~1..main"])

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=2
    LANE_GATE_POLL_S=1
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stub.log"), "")

    on_exit(fn -> System.cmd("chmod", ["-R", "u+rwX", dir], stderr_to_stdout: true) end)
    :ok
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    out
  end

  defp gate(dir, spec \\ "files:test/ok_test.exs") do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|exec bash "$0" demo "$2" < "$1"|,
        @gate,
        Path.join(dir, "b.bundle"),
        spec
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
          ]
    )
  end

  # An untracked tree the way a test left it: a directory at 0555 holding a file.
  defp read_only_tree!(clone) do
    tree = Path.join(clone, "packages/x/tmp/run-1/.git/gatehouse")
    File.mkdir_p!(tree)
    File.write!(Path.join(tree, "friction.jsonl"), "{}\n")
    File.chmod!(tree, 0o555)
    tree
  end

  test "a read-only untracked tree is made writable and the reset removes it", %{tmp_dir: dir} do
    tree = read_only_tree!(Path.join(dir, "clone"))

    {out, status} = gate(dir)

    assert status == 0, out
    assert out =~ ~r/^lane-gate: seat 1 of demo runs tree [0-9a-f]+ /m, out
    refute File.exists?(tree)
    refute out =~ "reset failed", out
  end

  test "a seat whose reset still fails is reported once and the run takes the next seat", %{
    tmp_dir: dir
  } do
    real = System.find_executable("git")

    File.write!(Path.join(dir, "bin/git"), """
    #!/bin/sh
    case "$*" in
      "-C #{Path.join(dir, "clone")} clean"*) echo "warning: failed to remove stuck" >&2; exit 1 ;;
    esac
    exec #{real} "$@"
    """)

    File.chmod!(Path.join(dir, "bin/git"), 0o755)

    {out, status} = gate(dir)
    assert status == 0, out
    assert out =~ ~r/^lane-gate: seat 2 of demo runs tree [0-9a-f]+ /m, out
    assert [_] = Regex.scan(~r/^lagrange-lane-gate: seat 1 of demo reset failed/m, out), out

    {again, status} = gate(dir, "files:test/ok_test.exs:1")
    assert status == 0, again
    assert again =~ ~r/^lane-gate: seat 2 of demo runs tree /m, again
    refute again =~ "reset failed", again
  end
end
