# protects: deployment/FR-1690, no process of a lane-gate run can signal every process of the account: the run's
# command starts under `lagrange-killshield`, whose seccomp filter refuses kill(-1); deployment/FR-1691,
# `lagrange-lane-gate REPO killed` counts per second the units of the account that ended by SIGKILL
defmodule LagrangeHost.LoopHostKillShieldTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @files Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files")
  @gate Path.join(@files, "lagrange-lane-gate")
  @shield Path.join(@files, "lagrange-killshield")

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
    [ "$1" = deps.get ] && exit 0
    printf '3 tests, 0 failures\n'
    """,
    # Records the command the unit would run, then runs it.
    "systemd-run" => ~S"""
    #!/bin/sh
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
      esac
      shift
    done
    echo "unit runs ${1##*/}" >> "$STUB_LOG"
    exec "$@"
    """,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "as" => ~S"""
    #!/bin/sh
    echo "as runs" >> "$STUB_LOG"
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    exec "$@"
    """,
    "shield-ok" => ~S"""
    #!/bin/sh
    [ "$1" = --check ] && exit 0
    echo "shield runs ${1##*/}" >> "$STUB_LOG"
    exec "$@"
    """,
    "shield-broken" => "#!/bin/sh\n[ \"$1\" = --check ] && exit 1\nexec \"$@\"\n",
    "journalctl" => ~S"""
    #!/bin/sh
    echo "journalctl $*" >> "$STUB_LOG"
    cat "$STUB_JOURNAL"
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
    File.write!(Path.join(work, "test/a_test.exs"), "x\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "mirror.git")])
    git(dir, ["clone", "-q", Path.join(dir, "mirror.git"), Path.join(dir, "clone")])
    File.mkdir_p!(Path.join(dir, "clone/deps"))
    File.write!(Path.join(work, "test/a_test.exs"), "y\n")
    git(dir, ["-C", work, "commit", "-q", "-am", "two"])
    git(dir, ["-C", work, "bundle", "create", "-q", Path.join(dir, "b.bundle"), "main~1..main"])

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stub.log"), "")
    :ok
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    out
  end

  defp conf(dir, extra) do
    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(dir, "bin/as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    #{extra}
    """)
  end

  defp entry(dir, args) do
    System.cmd(
      "sh",
      [
        "-c",
        ~S|f="$1"; shift; exec bash "$0" demo "$@" < "$f"|,
        @gate,
        Path.join(dir, "b.bundle") | args
      ],
      stderr_to_stdout: true,
      env:
        @git_env ++
          [
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "stub.log")},
            {"STUB_JOURNAL", Path.join(dir, "journal")},
            {"XDG_STATE_HOME", Path.join(dir, "state")},
            {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"MIX_DEPS_PATH", nil},
            {"MIX_ENV", nil}
          ]
    )
  end

  defp log(dir),
    do: dir |> Path.join("stub.log") |> File.read!() |> String.split("\n", trim: true)

  # What the unit ran; the entry prepares the seat through `as` before it.
  defp unit_log(dir),
    do: dir |> log() |> Enum.drop_while(&(not String.starts_with?(&1, "unit runs")))

  # Signal 0 sends nothing: an unshielded kill(-1, 0) here signals no process either.
  @tag scenario: "deployment/FR-1690/S1"
  @tag :linux_host
  test "the shield refuses kill(-1) and passes a kill of the own pid of the shell" do
    assert {_, 0} = System.cmd(@shield, ["--check"], stderr_to_stdout: true)

    script = ~S"kill -0 -1; echo every=$?; kill -0 $$; echo own=$?"
    assert {out, 0} = System.cmd(@shield, ["sh", "-c", script], stderr_to_stdout: true)
    assert out =~ "every=1", out
    assert out =~ "own=0", out

    # A run of this suite under a guard or a shield is shielded already, so the bare
    # shell's kill(-1) may be refused too; its own pid it always signals.
    assert {bare, 0} = System.cmd("sh", ["-c", script], stderr_to_stdout: true)
    assert bare =~ "own=0", bare
  end

  @tag scenario: "deployment/FR-1690/S2"
  @tag :flock
  test "the run command starts under the shield, and without it when its check fails", %{
    tmp_dir: dir
  } do
    conf(dir, "LANE_GATE_SHIELD=#{Path.join(dir, "bin/shield-ok")}")
    assert {out, 0} = entry(dir, ["files:test/a_test.exs"])
    assert unit_log(dir) == ["unit runs shield-ok", "shield runs as", "as runs"], out
    refute out =~ "no kill shield", out

    File.write!(Path.join(dir, "stub.log"), "")
    # The green verdict of the first run would answer the second.
    File.rm_rf!(Path.join(dir, "logs/lane-gate-demo-green"))
    conf(dir, "LANE_GATE_SHIELD=#{Path.join(dir, "bin/shield-broken")}")
    assert {out, 0} = entry(dir, ["files:test/a_test.exs"])
    assert unit_log(dir) == ["unit runs as", "as runs"], out

    assert out =~
             "lane-gate: the run has no kill shield: #{Path.join(dir, "bin/shield-broken")} fails its check",
           out
  end

  @tag scenario: "deployment/FR-1690/S2"
  @tag :linux_host
  test "the shield of the role is the default beside the entry", %{tmp_dir: dir} do
    conf(dir, "")
    assert {out, 0} = entry(dir, ["files:test/a_test.exs"])
    assert unit_log(dir) == ["unit runs lagrange-killshield", "as runs"], out
  end

  @tag scenario: "deployment/FR-1691/S1"
  test "killed prints each second with its count of units ended by SIGKILL", %{tmp_dir: dir} do
    conf(dir, "")

    File.write!(Path.join(dir, "journal"), """
    1795995702.101 h systemd[4936]: lagrange-lane-gate-lagrange-13.service: Main process exited, code=killed, status=9/KILL
    1795995702.402 h systemd[4936]: gatehouse-heavy-1-ed18.service: Main process exited, code=killed, status=9/KILL
    1795995702.903 h systemd[4936]: docker.service: Main process exited, code=killed, status=9/KILL
    1795995702.950 h systemd[4936]: lagrange-lane-gate-lagrange-19.service: Main process exited, code=exited, status=137/n/a
    1795995600.000 h systemd[4936]: gatehouse-heavy-2-aa11.service: Main process exited, code=killed, status=9/KILL
    1795995650.000 h systemd[4936]: lagrange-lane-gate-lagrange-2.service: Main process exited, code=killed, status=15/TERM
    """)

    assert {out, 0} = entry(dir, ["killed"])
    assert out == "killed 1795995600 1\nkilled 1795995702 3\n"
    assert [call] = log(dir)
    assert call =~ "--user", call
    assert call =~ "--since -3600s", call
  end

  @tag scenario: "deployment/FR-1692/S2"
  test "the collector writes the SIGKILL seconds of the check host, and drops them when it cannot ask",
       %{tmp_dir: dir} do
    stub = fn name, body ->
      path = Path.join(dir, name)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
      path
    end

    systemctl = stub.("systemctl", "exit 0\n")
    ps = stub.("ps", "exit 0\n")
    File.mkdir_p!(Path.join(dir, "proc"))

    ssh =
      stub.("ssh", ~S"""
      echo "$*" >> "$STUB_LOG"
      [ -e "$STUB_DOWN" ] && exit 255
      case "$*" in
        *" killed") printf 'killed 1795995600 3\nnoise\nkilled 1795995702 40\n' ;;
        *" seats") echo "lane-gate: 3 of 16 seats of lagrange free" ;;
      esac
      """)

    conf = Path.join(dir, "mix.env")
    File.write!(conf, "LAGRANGE_MIX_HOST=gate@seat\nLAGRANGE_MIX_REPOS=\"lagrange resher\"\n")
    out = Path.join(dir, "units")

    collect = fn ->
      System.cmd(Path.join(@files, "lagrange-health-units"), ["--probe", out],
        env: [
          {"LAGRANGE_SYSTEMCTL", systemctl},
          {"LAGRANGE_PS", ps},
          {"LAGRANGE_PROC", Path.join(dir, "proc")},
          {"LAGRANGE_MIX_CONF", conf},
          {"LAGRANGE_MIX_SSH", ssh},
          {"STUB_LOG", Path.join(dir, "stub.log")},
          {"STUB_DOWN", Path.join(dir, "down")}
        ],
        stderr_to_stdout: true
      )
    end

    assert {_, 0} = collect.()

    assert File.read!(Path.join(out, "killed-host.txt")) ==
             "killed 1795995600 3\nkilled 1795995702 40\n"

    assert Enum.count(log(dir), &String.ends_with?(&1, " killed")) == 1

    assert Enum.any?(
             log(dir),
             &String.ends_with?(&1, "gate@seat lagrange-lane-gate lagrange killed")
           )

    File.write!(Path.join(dir, "down"), "")
    assert {_, 0} = collect.()
    refute File.exists?(Path.join(out, "killed-host.txt"))
  end
end
