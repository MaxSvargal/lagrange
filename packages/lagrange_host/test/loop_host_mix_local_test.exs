# protects: deployment/FR-2022 a light gate the check host answers busy runs at once in the warm checkout of the loop
# host, niced, one at a time per repository, its verdict rows naming host=local; a heavy gate and a run whose mix.lock
# differs from the warm checkout's wait for a seat as before; coding-loop/FR-1919 the local run, too, starts only while
# this host's CPU is under its ceiling
defmodule LagrangeHost.LoopHostMixLocalTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @shim Path.join(@role, "files/lagrange-mix")
  @gate Path.join(@role, "files/lagrange-lane-gate")

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@localhost"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@localhost"},
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"}
  ]

  # `mix` is the seat's, `warm-mix` the toolchain's mix of this host: `gaterun` rewrites lib/a.ex and records a
  # verdict row, every other command exits 3.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && exit 0
    echo "seat mix $*" >> "$STUB_LOG"
    exit 3
    """,
    "warm-mix" => ~S"""
    #!/bin/sh
    echo "warm mix $* in ${PWD##*/} nice $(nice) run ${LAGRANGE_MIX_RUN%%:*} only ${GATEHOUSE_LOCAL_ONLY:-none}" >> "$STUB_LOG"
    [ -z "${STUB_HOLD:-}" ] || sleep "$STUB_HOLD"
    case "$1" in
      gaterun) printf 'formatted\n' > lib/a.ex
        r="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse"; mkdir -p "$r"
        printf '{"gate":"precommit","status":"ok","tree":"%s"}\n' "$2" >> "$r/verdicts.jsonl"; exit 0 ;;
    esac
    exit 3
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
    """,
    "ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    shift
    shift
    exec bash "$LANE_GATE" "$@"
    """,
    "busy-ssh" => ~S"""
    #!/bin/bash
    if [ ! -e "$STUB_LOG.busy" ]; then
      : > "$STUB_LOG.busy"
      echo "lagrange-lane-gate: all 1 lane-gate seats of demo are busy: seat 1" >&2
      exit 75
    fi
    exec ssh "$@"
    """,
    "always-busy-ssh" => ~S"""
    #!/bin/bash
    echo "lagrange-lane-gate: all 1 lane-gate seats of demo are busy: seat 1" >&2
    exit 75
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
    File.mkdir_p!(Path.join(work, "lib"))
    File.write!(Path.join(work, "lib/a.ex"), "old\n")
    File.write!(Path.join(work, "mix.exs"), "x\n")
    File.write!(Path.join(work, "mix.lock"), "%{dep: 1}\n")
    File.write!(Path.join(work, ".gitignore"), "_build/\ndeps/\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "demo.git")])
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), Path.join(dir, "clone")])
    git(dir, ["-C", work, "remote", "add", "origin", Path.join(dir, "demo.git")])
    git(dir, ["-C", work, "fetch", "-q", "origin"])
    File.mkdir_p!(Path.join(dir, "clone/deps"))

    warm = Path.join(dir, "cache/warm/demo")
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), warm])
    File.mkdir_p!(Path.join(warm, "deps/dep"))
    File.write!(Path.join(work, "lib/b.ex"), "untracked\n")

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stat0"), "cpu  0 0 0 0 0 0 0 0 0 0\n")
    File.write!(Path.join(dir, "stat79"), "cpu  50 4 10 15 6 5 5 5 0 0\n")
    File.write!(Path.join(dir, "stat80"), "cpu  51 4 10 14 6 5 5 5 0 0\n")
    File.write!(Path.join(dir, "stub.log"), "")
    {:ok, work: work, warm: warm}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    String.trim(out)
  end

  defp mix(dir, args, env) do
    bin = Path.join(dir, "bin")

    System.cmd("bash", [@shim | args],
      cd: Path.join(dir, "work"),
      stderr_to_stdout: true,
      env:
        @git_env ++
          [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "stub.log")},
            {"LANE_GATE", @gate},
            {"XDG_STATE_HOME", Path.join(dir, "state")},
            {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
            {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
            {"LAGRANGE_MIX_CONF", Path.join(dir, "none.env")},
            {"LAGRANGE_MIX_HOST", "gate@seat"},
            {"LAGRANGE_MIX_REAL", Path.join(bin, "warm-mix")},
            {"LAGRANGE_MIX_CACHE", Path.join(dir, "cache")},
            {"LAGRANGE_MIX_SSH", Path.join(bin, "busy-ssh")},
            {"LAGRANGE_MIX_POLL_S", "1"},
            {"LAGRANGE_MIX_STAT", stat(dir, 80)},
            {"LAGRANGE_MIX_SLOT_DIR", Path.join(dir, "slots")},
            {"LAGRANGE_MIX_DISK_FLOOR_KB", "0"},
            {"MIX_DEPS_PATH", nil},
            {"MIX_BUILD_PATH", nil},
            {"MIX_ENV", nil}
          ] ++ env
    )
  end

  defp log(dir), do: File.read!(Path.join(dir, "stub.log"))

  defp stat(dir, busy), do: Path.join(dir, "stat0") <> ":" <> Path.join(dir, "stat#{busy}")

  @tag scenario: "deployment/FR-2022/S1"
  test "a busy light gate runs at once in the warm checkout here, niced, and records host local",
       %{
         tmp_dir: dir,
         work: work,
         warm: warm
       } do
    head = git(dir, ["-C", warm, "rev-parse", "HEAD"])
    {out, 0} = mix(dir, ["gaterun", "tree1"], [{"LAGRANGE_MIX_STAT", stat(dir, 79)}])

    assert out =~
             "every seat of demo on gate@seat is busy; the light run goes to the warm checkout",
           out

    refute out =~ "waits for the first free seat"
    refute out =~ "build:fallback:130"
    assert log(dir) =~ "warm mix gaterun tree1 in demo nice 19 run local only 1\n"
    refute log(dir) =~ "seat mix"

    assert File.read!(Path.join(work, "lib/a.ex")) == "formatted\n"
    assert File.read!(Path.join(work, "lib/b.ex")) == "untracked\n"

    assert File.read!(Path.join(work, ".git/gatehouse/verdicts.jsonl")) ==
             ~s({"gate":"precommit","status":"ok","tree":"tree1","host":"local"}\n)

    assert git(dir, ["-C", warm, "rev-parse", "HEAD"]) == head
    assert git(dir, ["-C", warm, "symbolic-ref", "--short", "HEAD"]) == "main"
    assert git(dir, ["-C", warm, "status", "--short"]) == ""
    assert File.dir?(Path.join(warm, "deps/dep"))
  end

  @tag scenario: "deployment/FR-2022/S2"
  test "a busy heavy gate waits for a seat as before and never runs in the warm checkout", %{
    tmp_dir: dir
  } do
    {out, 3} = mix(dir, ["prepush"], [])

    assert out =~ "this run waits for the first free seat", out
    refute out =~ "warm checkout"
    assert log(dir) =~ "seat mix prepush"
    refute log(dir) =~ "warm mix"
  end

  @tag scenario: "deployment/FR-2022/S3"
  test "a second local run of the repository waits on the warm checkout lock", %{
    tmp_dir: dir,
    warm: warm
  } do
    lock = Path.join(warm, ".git/lagrange-mix-local.lock")
    held = Path.join(dir, "held")

    holder =
      Task.async(fn ->
        System.cmd("sh", ["-c", "exec 7>> \"$0\"; flock 7; : > \"$1\"; sleep 2", lock, held])
      end)

    wait_for(held)

    {out, 0} =
      mix(dir, ["gaterun", "tree2"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/always-busy-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)}
      ])

    assert out =~ "another local run of demo holds #{warm}; this run waits for it", out
    assert log(dir) =~ "warm mix gaterun tree2 in demo"
    Task.await(holder)
  end

  @tag scenario: "deployment/FR-2022/S4"
  test "a changed mix.lock skips the local run: it waits for a seat", %{
    tmp_dir: dir,
    work: work
  } do
    File.write!(Path.join(work, "mix.lock"), "%{dep: 2}\n")
    {out, 3} = mix(dir, ["test"], [])

    assert out =~ "mix.lock differs from the warm checkout's", out
    assert out =~ "this run waits for the first free seat"
    assert log(dir) =~ "seat mix test"
    refute log(dir) =~ "warm mix"

    File.rm_rf!(Path.join(dir, "cache/warm"))
    File.rm!(Path.join(dir, "stub.log.busy"))
    {out, 3} = mix(dir, ["test"], [])
    assert out =~ "no warm checkout of demo", out
    refute log(dir) =~ "warm mix"
  end

  defp wait_again(path, tries) do
    Process.sleep(50)
    wait_for(path, tries - 1)
  end

  defp wait_for(path, tries \\ 100) do
    cond do
      File.exists?(path) -> :ok
      tries == 0 -> flunk("#{path} never appeared")
      true -> wait_again(path, tries)
    end
  end
end
