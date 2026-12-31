# protects: coding-loop/FR-1919 no mix command builds or tests on the loop host; deployment/FR-1676 the mix
# of a loop host runs each command on a lane-gate seat of the check host and brings back its output, its exit and
# only the files, index and commit it changed, waits for a busy seat, runs the loop's own VM here on the seat's
# build and falls back here with build:fallback:130 when the check host does not answer, its local runs set
# GATEHOUSE_LOCAL_ONLY=1 so no route places them twice (testing/FR-1616); deployment/FR-1677 the
# entry runs a mix gate in a seat and sends its result on stdout; testing/FR-1609/S3 the verdict a hook gate
# recorded on the seat reaches the record of the checkout; testing/FR-1833/S3 the seat run's ignored record of
# reds comes back; coding-loop/FR-1919 a fallback here waits for CPU under the ceiling, a free slot and disk over the
# floor, and a second check host takes it with --fallback unless its CPU is at its ceiling; deployment/FR-2040/S1 a run
# asks the class its caller names; deployment/FR-2041/S1 the installs run here; coding-loop/FR-2253 a check host that
# refuses the key is no busy host: the run drops it, a light gate runs in the warm checkout here and a run with no host
# left exits 69 before its first poll; testing/FR-9162/S4 an admitted fallback run gets the CPU quota of the host bound;
# coding-loop/FR-12294 a loop command that runs here in a checkout past its build runs on that build;
# verification/FR-10453 the result file of a task gate reaches the seat; deployment/FR-12274 a commit made on the seat
# carries the sender's identity, and a repository with an identity of its own keeps it there;
# coding-loop/FR-2170 the loop's VM and its read-only commands take no fallback slot;
# coding-loop/FR-12498 a busy loop command runs on a cached build of its own dependencies, and the cache keeps main's;
# coding-loop/FR-2171 a slot past its lease no longer counts and its holder lives;
# deployment/FR-12312 a run whose connection ends is joined again or
# its kept result fetched, started again once when it is gone, and ended with no verdict after a second loss
# guards: coding-loop/FR-2253 a git-shell refusal (exit 128, "unrecognized command") is a refused host, and a mix
# inside a lane-gate seat run never leaves the seat
defmodule LagrangeHost.LoopHostMixTest do
  use ExUnit.Case, async: true

  @moduletag :flock
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @shim Path.join(@role, "files/lagrange-mix")
  @gate Path.join(@role, "files/lagrange-lane-gate")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@localhost"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@localhost"},
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"}
  ]

  # The seat's mix: `format` rewrites lib/a.ex, `commitit` commits, `elsewhere` commits in a repository of its own,
  # `compile` writes a beam; every other command exits 3. The local mix (the toolchain's) records how it ran.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && { echo "Resolving Hex dependencies"; exit 0; }
    echo "seat mix $* in ${PWD##*/} env ${MIX_ENV:-none} deps ${MIX_DEPS_PATH:-none}" >> "$STUB_LOG"
    echo "seat build root ${MIX_BUILD_ROOT:-none}" >> "$STUB_LOG"
    [ -e _build/dev/keep ] && echo "seat has the sender's _build" >> "$STUB_LOG"
    echo "Compiling 3 files (.ex)"
    case "$1" in
      fmtin) echo "stdin: $(cat)"; exit 0 ;;
      gatefile) echo "gate: ${GATEHOUSE_TASK_GATE#"$(git rev-parse --show-toplevel)/"} $(cat "$GATEHOUSE_TASK_GATE")"; exit 0 ;;
      gaterun) r="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse"; mkdir -p "$r"
        printf '{"gate":"precommit","status":"passed","tree":"%s"}\n' "$(git write-tree)" >> "$r/verdicts.jsonl"; exit 0 ;;
      format) printf 'formatted\n' > lib/a.ex; exit 3 ;;
      joined) until [ -n "$(ls "${STUB_LOG%/*}/logs/lane-gate-demo-1.lock/clients")" ]; do sleep 0.1; done
        printf 'formatted\n' > lib/a.ex; exit 3 ;;
      commitit) git add -A && git commit -q -m "made on the seat"; exit 0 ;;
      elsewhere) d="$(mktemp -d)"; cd "$d" && git init -q . && git config user.name Ana && git config user.email ana@example.com
        git commit -q --allow-empty -m own; git log -1 --format='elsewhere: %an <%ae> %cn <%ce>'
        echo "seat setting: $(git config seat.own), env ${GIT_AUTHOR_NAME:-none} ${GIT_COMMITTER_EMAIL:-none}"; rm -rf "$d"; exit 0 ;;
      reds) n=$(($(cat "$STUB_LOG.reds" 2>/dev/null || echo 0) + 1)); echo "$n" > "$STUB_LOG.reds"
        mkdir -p .gatehouse && printf '/reds.jsonl\n/.gitignore\n' > .gatehouse/.gitignore
        printf '{"step":"run%s"}\n' "$n" > .gatehouse/reds.jsonl; exit 1 ;;
      compile) mkdir -p "_build/${MIX_ENV:-dev}/lib/app/ebin" deps/dep/include && echo beam > "_build/${MIX_ENV:-dev}/lib/app/ebin/a.beam"
        echo hrl > deps/dep/include/h.hrl && mkdir -p "_build/${MIX_ENV:-dev}/lib/dep" &&
        ln -s ../../../../deps/dep/include "_build/${MIX_ENV:-dev}/lib/dep/include"
        mkdir -p packages/app/priv && echo tool > packages/app/priv/tool &&
        ln -s ../../../../packages/app/priv "_build/${MIX_ENV:-dev}/lib/app/priv"; exit 0 ;;
    esac
    exit 3
    """,
    "local-mix" => ~S"""
    #!/bin/sh
    case "$*" in *"loop watch") : > "$STUB_LOG.watch"; while [ -e "$STUB_LOG.watch" ]; do sleep 0.1; done ;; esac
    echo "local mix $* run ${LAGRANGE_MIX_RUN%%:*} build ${MIX_BUILD_PATH:-none} only ${GATEHOUSE_LOCAL_ONLY:-none}" >> "$STUB_LOG"
    echo "$1 ${MIX_DEPS_PATH:-none}" >> "$STUB_LOG.deps"
    echo "$1 at $(nice) run ${LAGRANGE_MIX_RUN%%:*}" >> "$STUB_LOG.nice"
    if [ -n "${MIX_BUILD_PATH:-}" ]; then
      if flock -n -x "${MIX_BUILD_PATH%/_build/*}/.done" true; then echo "build unheld"; else echo "build held"; fi >> "$STUB_LOG"
    fi
    exit 0
    """,
    "systemd-run" => ~S"""
    #!/bin/sh
    : > "$STUB_LOG.systemd-run"
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --property=CPUQuota=*) echo "quota ${1#--property=CPUQuota=}" >> "$STUB_LOG" ;;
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
    echo "ssh $1" >> "$STUB_LOG"
    shift
    shift
    for a; do case "$a" in --*) echo "gate arg $a" >> "$STUB_LOG" ;; esac; done
    exec env -u MIX_BUILD_ROOT -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL \
      GIT_CONFIG_GLOBAL="$STUB_LOG.gitconfig" bash "$LANE_GATE" "$@"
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
    "dead-once-ssh" => ~S"""
    #!/bin/bash
    if [ ! -e "$STUB_LOG.dead" ]; then
      : > "$STUB_LOG.dead"
      echo "ssh: connect to host seat port 22: Connection refused" >&2
      exit 255
    fi
    exec ssh "$@"
    """,
    "pair-ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    if [ "$1" = gate@seat ]; then
      echo "lagrange-lane-gate: all 1 lane-gate seats of demo are busy: seat 1" >&2
      exit 75
    fi
    echo "ssh $1 ${!#}" >> "$STUB_LOG"
    shift
    shift
    LAGRANGE_LANE_GATE_STAT="$SECOND_STAT" LANE_GATE_LOAD_CORES=8 exec bash "$LANE_GATE" "$@"
    """,
    "dead-ssh" => ~S"""
    #!/bin/sh
    echo "ssh: connect to host seat port 22: Connection refused" >&2
    exit 255
    """,
    "sizing-ssh" => ~S"""
    #!/bin/bash
    cat > "$STUB_LOG.in"
    wc -c < "$STUB_LOG.in" >> "$STUB_LOG.sizes"
    exec ssh "$@" < "$STUB_LOG.in"
    """,
    "refuse-ssh" => ~S"""
    #!/bin/bash
    echo "asked" >> "$STUB_LOG.asks"
    echo "gate@10.0.0.9: ${REFUSE_TEXT:-Permission denied (publickey).}" >&2
    exit "${REFUSE_EXIT:-255}"
    """,
    "refuse-primary-ssh" => ~S"""
    #!/bin/bash
    args=("$@")
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    echo "asked $1" >> "$STUB_LOG.asks"
    if [ "$1" = gate@seat ]; then
      echo "gate@seat: Permission denied (publickey)." >&2
      exit 255
    fi
    if [ ! -e "$STUB_LOG.busy2" ]; then
      : > "$STUB_LOG.busy2"
      echo "lagrange-lane-gate: all 1 lane-gate seats of demo are busy: seat 1" >&2
      exit 75
    fi
    exec ssh "${args[@]}"
    """,
    # The connection of each run ends as the next line of $STUB_LOG.drops says: after the seat's first line, after the
    # run, with the run gone, or before any answer.
    "drop-ssh" => ~S"""
    #!/bin/bash
    echo "$*" >> "$STUB_LOG.options"
    drop="$(head -n 1 "$STUB_LOG.drops")"
    sed 1d "$STUB_LOG.drops" > "$STUB_LOG.rest" && mv "$STUB_LOG.rest" "$STUB_LOG.drops"
    case "$drop" in
      seated | ended)
        cat > "$STUB_LOG.in"
        ssh "$@" < "$STUB_LOG.in" > /dev/null 2> "$STUB_LOG.away" &
        until grep '^lane-gate: seat' "$STUB_LOG.away" >&2; do sleep 0.1; done
        [ "$drop" = seated ] || wait ;;
      gone) echo "lane-gate: seat 1 of demo runs tree 0" >&2 ;;
      silent) ;;
      *) exec ssh "$@" ;;
    esac
    echo "Connection to seat closed by remote host." >&2
    exit 255
    """,
    "mute-ssh" => ~S"""
    #!/bin/bash
    ssh "$@" > /dev/null
    """,
    "hung-ssh" => ~S"""
    #!/bin/sh
    : > "$STUB_LOG.hung"
    exec sleep 60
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
    File.write!(Path.join(work, ".gitignore"), "_build/\ndeps/\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "demo.git")])
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), Path.join(dir, "clone")])
    git(dir, ["-C", work, "remote", "add", "origin", Path.join(dir, "demo.git")])
    git(dir, ["-C", work, "fetch", "-q", "origin"])
    File.mkdir_p!(Path.join(dir, "clone/deps"))

    File.write!(Path.join(work, "lib/b.ex"), "staged\n")
    git(dir, ["-C", work, "add", "lib/b.ex"])
    File.write!(Path.join(work, "lib/c.ex"), "untracked\n")
    File.mkdir_p!(Path.join(work, "_build/dev"))
    File.write!(Path.join(work, "_build/dev/keep"), "local\n")

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    LAGRANGE_MIX_CPU_CEIL_PCT=80
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "load-high"), "999.00 999.00 999.00 1/100 1234\n")
    File.write!(Path.join(dir, "stat0"), "cpu  0 0 0 0 0 0 0 0 0 0\n")
    File.write!(Path.join(dir, "stat79"), "cpu  50 4 10 15 6 5 5 5 0 0\n")
    File.write!(Path.join(dir, "stat80"), "cpu  51 4 10 14 6 5 5 5 0 0\n")
    File.mkdir_p!(Path.join(dir, "slots"))
    File.write!(Path.join(dir, "stub.log"), "")

    File.write!(
      Path.join(dir, "stub.log.gitconfig"),
      "[user]\n\tname = seat\n\temail = seat@localhost\n[seat]\n\town = kept\n"
    )

    {:ok, work: work}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    String.trim(out)
  end

  defp mix(dir, args, env \\ []) do
    System.cmd("bash", [@shim | args],
      cd: Path.join(dir, "work"),
      stderr_to_stdout: true,
      env: mix_env(dir, env)
    )
  end

  defp mix_env(dir, env) do
    bin = Path.join(dir, "bin")

    Enum.reject(
      @git_env ++
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"STUB_LOG", Path.join(dir, "stub.log")},
          {"LANE_GATE", @gate},
          {"XDG_STATE_HOME", Path.join(dir, "state")},
          {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")},
          {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
          {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "none")},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "none.env")},
          {"LAGRANGE_MIX_HOST", "gate@seat"},
          {"LAGRANGE_MIX_REAL", Path.join(bin, "local-mix")},
          {"LAGRANGE_MIX_CACHE", Path.join(dir, "cache")},
          {"LAGRANGE_MIX_POLL_S", "1"},
          {"LAGRANGE_MIX_STAT", stat(dir, 80)},
          {"LAGRANGE_MIX_SLOT_DIR", Path.join(dir, "slots")},
          {"LAGRANGE_MIX_DISK_FLOOR_KB", "0"},
          {"LAGRANGE_MIX_MEM_FLOOR_KB", "0"},
          {"LAGRANGE_MIX_GATE_FLOOR_KB", "0"},
          {"LAGRANGE_MIX_SELF", "130"},
          {"LAGRANGE_MIX_RUN", nil},
          {"LANE_GATE_EXIT", nil},
          {"LANE_GATE_RUN", nil},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil},
          {"MIX_BUILD_ROOT", nil},
          {"LAGRANGE_MIX_RUN", nil},
          {"GATEHOUSE_LOCAL_ONLY", nil},
          {"CLAUDECODE", nil},
          {"MIX_ENV", nil}
        ],
      &List.keymember?(env, elem(&1, 0), 0)
    ) ++ env
  end

  defp log(dir), do: File.read!(Path.join(dir, "stub.log"))

  defp stat(dir, busy), do: Path.join(dir, "stat0") <> ":" <> Path.join(dir, "stat#{busy}")

  defp wait_for(path, tries \\ 100) do
    cond do
      File.exists?(path) ->
        :ok

      tries == 0 ->
        flunk("#{path} never appeared")

      true ->
        Process.sleep(50)
        wait_for(path, tries - 1)
    end
  end

  @tag scenario: "coding-loop/FR-1919/S1"
  test "a MIX_BUILD_ROOT in the tree of the caller is not sent: the seat builds in its own _build",
       %{tmp_dir: dir, work: work} do
    root = Path.join(work, "_build/as-dev2bel")
    {out, status} = mix(dir, ["format", "--check-formatted"], [{"MIX_BUILD_ROOT", root}])

    assert status == 3, out
    assert log(dir) =~ "seat build root none\n"
  end

  @tag scenario: "coding-loop/FR-1919/S1"
  test "a command runs on the seat: its output and exit, the file it changed back, never _build",
       %{
         tmp_dir: dir,
         work: work
       } do
    {out, status} = mix(dir, ["format", "--check-formatted"], [{"MIX_ENV", "test"}])

    assert status == 3, out
    assert out =~ ~r/^lane-gate: seat 1 of demo runs tree [0-9a-f]+ /m
    assert out =~ "Compiling 3 files (.ex)"
    assert log(dir) =~ "ssh gate@seat\n"
    assert log(dir) =~ "seat mix format --check-formatted in clone env test deps none\n"
    refute log(dir) =~ "seat has the sender's _build"
    refute log(dir) =~ "local mix"

    assert File.read!(Path.join(work, "lib/a.ex")) == "formatted\n"
    assert File.read!(Path.join(work, "_build/dev/keep")) == "local\n"
    assert git(dir, ["-C", work, "status", "--short"]) == "M lib/a.ex\nA  lib/b.ex\n?? lib/c.ex"
    assert git(dir, ["-C", work, "for-each-ref", "refs/lagrange-mix"]) == ""
  end

  @tag scenario: "deployment/FR-12312/S1"
  test "a lost connection joins its run again", %{tmp_dir: dir, work: work} do
    kept(
      dir,
      work,
      "seated",
      "joined",
      "in lagrange-runs.slice as lagrange-lane-gate-demo-1, attached"
    )
  end

  @tag scenario: "deployment/FR-12312/S1"
  test "a connection lost twice while it joins ends no run", %{tmp_dir: dir, work: work} do
    kept(
      dir,
      work,
      "seated\nsilent",
      "joined",
      "in lagrange-runs.slice as lagrange-lane-gate-demo-1, attached"
    )
  end

  @tag scenario: "deployment/FR-12312/S2"
  test "a run that ended without its caller gives the result it kept", %{tmp_dir: dir, work: work} do
    kept(dir, work, "ended", "format", "this is the result it kept")
  end

  @tag scenario: "deployment/FR-12312/S3"
  test "a run the seat does not know starts again once", %{tmp_dir: dir, work: work} do
    kept(dir, work, "gone", "format", "the run starts again, once")
  end

  @tag scenario: "deployment/FR-12312/S3"
  test "a run the seat lost starts again once when the first question went unheard", %{
    tmp_dir: dir,
    work: work
  } do
    kept(dir, work, "gone\nsilent", "format", "the run starts again, once")
  end

  defp kept(dir, work, drops, command, text) do
    {out, status} = dropped(dir, drops, command)

    assert status == 3, out
    assert out =~ text, out
    assert File.read!(Path.join(work, "lib/a.ex")) == "formatted\n"
    assert [_] = Regex.scan(~r/^seat mix #{command} /m, log(dir))
  end

  @tag scenario: "deployment/FR-12312/S4"
  test "a run lost twice ends with no verdict and changes nothing", %{tmp_dir: dir, work: work} do
    {out, status} = dropped(dir, "gone\nsilent\ngone\nsilent", "format")

    assert status == 75, out
    assert out =~ "no verdict: the connection to gate@seat ended", out
    assert File.read!(Path.join(work, "lib/a.ex")) == "old\n"
    refute log(dir) =~ "seat mix format"
  end

  @tag scenario: "deployment/FR-12312/S5"
  test "a run has a connection of its own that notices a dead peer", %{tmp_dir: dir} do
    {out, 3} = dropped(dir, "", "format")
    options = File.read!(Path.join(dir, "stub.log.options"))

    for option <- ~w(ControlPath=none ServerAliveInterval=15 ServerAliveCountMax=4),
        do: assert(options =~ "-o #{option} ", out)
  end

  defp dropped(dir, drops, command) do
    File.write!(Path.join(dir, "stub.log.drops"), drops <> "\n")
    rejoin_s = if drops =~ "gone", do: "0", else: "60"
    ssh = Path.join(dir, "bin/drop-ssh")
    mix(dir, [command], [{"LAGRANGE_MIX_SSH", ssh}, {"LAGRANGE_MIX_REJOIN_S", rejoin_s}])
  end

  # guards: deployment/FR-2040 a run asks the seat class LAGRANGE_MIX_CLASS names, lane by default, so a
  # person's step or a main repair does not queue behind lane runs.
  @tag scenario: "deployment/FR-2040/S1"
  test "a run asks the lane gate for the class LAGRANGE_MIX_CLASS names, lane by default", %{
    tmp_dir: dir
  } do
    {out, 3} = mix(dir, ["test"])
    assert log(dir) =~ "gate arg --class=lane\n", out
    refute log(dir) =~ "--urgent"

    File.write!(Path.join(dir, "stub.log"), "")
    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_CLASS", "land"}, {"LAGRANGE_MIX_URGENT", "1"}])

    assert log(dir) =~
             ~r/^gate arg --class=land\ngate arg --urgent\n(gate arg --ticket=.*\n)?seat mix test/m,
           out

    File.write!(Path.join(dir, "stub.log"), "")
    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_CLASS", "main"}, {"LAGRANGE_MIX_URGENT", "1"}])
    assert log(dir) =~ ~r/^gate arg --class=main\n(gate arg --ticket=.*\n)?seat mix test/m, out
  end

  # guards: deployment/FR-12302 a landing no check host took asks again to wait there, ahead of the lane checks.
  @tag scenario: "deployment/FR-12302/S3"
  test "the second claim of a landing asks the lane gate to wait, that of a lane does not", %{
    tmp_dir: dir
  } do
    busy = {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")}

    {out, 3} = mix(dir, ["test"], [busy, {"LAGRANGE_MIX_CLASS", "land"}])
    assert log(dir) =~ "gate arg --class=land\n", out
    assert log(dir) =~ "gate arg --wait\n", out

    File.rm!(Path.join(dir, "stub.log.busy"))
    File.write!(Path.join(dir, "stub.log"), "")
    {out, 3} = mix(dir, ["test"], [busy])
    assert log(dir) =~ "gate arg --class=lane\n", out
    refute log(dir) =~ "--wait", out
  end

  # guards: deployment/FR-12308 a run with no check host ends on its own bound while this host has no room.
  @tag scenario: "deployment/FR-12308/S4"
  test "a run with no check host waits for room here and stops at its bound", %{tmp_dir: dir} do
    env = [
      {"LAGRANGE_MIX_HOST", ""},
      {"LAGRANGE_MIX_STAT", stat(dir, 80)},
      {"LAGRANGE_MIX_MAX_WAIT_S", "1"}
    ]

    {out, 75} = mix(dir, ["test"], env)
    assert out =~ "the run waits for room", out
    assert out =~ ~r/waited \d+ s for room here; stopped/, out
    refute log(dir) =~ "local mix", out
  end

  # guards: deployment/FR-2041 the commands that install into this account's mix run here at once, never
  # waiting on a seat.
  @tag scenario: "deployment/FR-2041/S1"
  test "local.hex, local.rebar and archive tasks run here with the real mix", %{tmp_dir: dir} do
    for args <- [["local.hex", "--force"], ["local.rebar", "--force"], ["archive.install", "x"]] do
      {out, 0} = mix(dir, args)
      assert log(dir) =~ "local mix #{Enum.join(args, " ")} run  build none only none\n", out
    end

    refute log(dir) =~ "ssh"
  end

  @tag scenario: "deployment/FR-2041/S1"
  test "deps.get runs here with the real mix and never calls the lane gate", %{tmp_dir: dir} do
    {out, 0} = mix(dir, ["deps.get"])
    assert log(dir) =~ "local mix deps.get run  build none only none\n", out
    refute log(dir) =~ "ssh"
    refute log(dir) =~ "gate arg"
  end

  @tag scenario: "testing/FR-1833/S3"
  test "the record of reds of a seat run comes back, replacing the last one, and git sees none",
       %{
         tmp_dir: dir,
         work: work
       } do
    reds = Path.join(work, ".gatehouse/reds.jsonl")

    for n <- 1..2 do
      {out, 1} = mix(dir, ["reds"])
      assert File.read!(reds) == ~s({"step":"run#{n}"}\n), out
    end

    assert git(dir, ["-C", work, "status", "--short"]) == "A  lib/b.ex\n?? lib/c.ex"
  end

  @tag scenario: ["deployment/FR-1676/S1", "deployment/FR-12274/S2"]
  test "a command that commits on the seat moves HEAD here to its commit", %{
    tmp_dir: dir,
    work: work
  } do
    head = git(dir, ["-C", work, "rev-parse", "HEAD"])
    {out, 0} = mix(dir, ["commitit"])

    assert git(dir, ["-C", work, "log", "-1", "--format=%s %an %cn <%ce>"]) ==
             "made on the seat t t <t@localhost>",
           out

    assert git(dir, ["-C", work, "rev-parse", "HEAD^"]) == head
    assert git(dir, ["-C", work, "status", "--short"]) == ""
  end

  @tag scenario: "deployment/FR-12274/S1"
  test "a repository with its own identity keeps it on the seat, beside the settings there", %{
    tmp_dir: dir
  } do
    {out, 0} = mix(dir, ["elsewhere"])
    assert out =~ "elsewhere: Ana <ana@example.com> Ana <ana@example.com>", out
    assert out =~ "seat setting: kept, env none none", out
  end

  @tag scenario: "deployment/FR-1676/S6"
  test "a command that reads stdin, as the hook format of a staged file, gets it on the seat", %{
    tmp_dir: dir,
    work: work
  } do
    {out, 0} =
      System.cmd(
        "sh",
        ["-c", "printf 'hello from the hook\\n' | \"$0\" \"$@\"", "bash", @shim, "fmtin", "-"],
        cd: work,
        stderr_to_stdout: true,
        env: mix_env(dir, [])
      )

    assert out =~ "stdin: hello from the hook\n"
    refute File.exists?(Path.join(work, ".lagrange-mix-stdin"))
    refute File.exists?(Path.join(dir, "clone/.lagrange-mix-stdin"))
  end

  @tag scenario: "verification/FR-10453/S9"
  test "the result file of a task gate in the git directory reaches the command on the seat", %{
    tmp_dir: dir,
    work: work
  } do
    file = Path.join(dir, "lagrange-task-gate.json")
    File.write!(file, ~s({"passed":["test/a_test.exs"]}))
    {out, 0} = mix(dir, ["gatefile"], [{"GATEHOUSE_TASK_GATE", file}])

    assert out =~ ~s(gate: .lagrange-mix-task-gate {"passed":["test/a_test.exs"]})
    refute File.exists?(Path.join(work, ".lagrange-mix-task-gate"))
  end

  @tag scenario: "coding-loop/FR-1919/S3"
  test "every seat busy and the loop host at 80% CPU: the run waits and takes the first free seat",
       %{
         tmp_dir: dir
       } do
    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")}])

    assert [_] = Regex.scan(~r/this run waits for the first free seat/, out)
    assert out =~ "this host's CPU is 80.0% busy, at or over its ceiling of 80%; this run waits"
    refute out =~ "build:fallback:130"

    assert log(dir) =~ "seat mix test in clone"
    refute log(dir) =~ "local mix"
  end

  @tag scenario: ["coding-loop/FR-1919/S2", "deployment/FR-2640/S1"]
  test "every seat busy and the loop host at 79% CPU: the run overflows here, niced, with the alert",
       %{
         tmp_dir: dir
       } do
    {out, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)}
      ])

    assert length(Regex.scan(~r/build:fallback:130 every seat of demo on gate@seat is busy/, out)) ==
             1,
           out

    assert log(dir) =~ "local mix test run fallback build none only 1\n"
    refute File.exists?(Path.join(dir, "stub.log.systemd-run"))
    assert File.read!(Path.join(dir, "stub.log.nice")) =~ "test at 19 run fallback\n"
    refute log(dir) =~ "seat mix"
  end

  @tag scenario: "deployment/FR-2640/S2"
  test "a light gate in the warm checkout stays in its caller's cgroup, niced", %{tmp_dir: dir} do
    warm = Path.join(dir, "cache/warm/demo")
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), warm])

    {out, 0} =
      mix(dir, ["format", "--check-formatted"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)}
      ])

    assert out =~ "the light run goes to the warm checkout #{warm}", out
    refute File.exists?(Path.join(dir, "stub.log.systemd-run"))
    assert File.read!(Path.join(dir, "stub.log.nice")) =~ "format at 19 run local\n"
  end

  @tag scenario: "deployment/FR-1676/S2"
  test "a check host that does not answer counts as busy: at its ceiling this host waits, then the seat runs it",
       %{
         tmp_dir: dir
       } do
    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-once-ssh")}])

    assert out =~ "the check host gate@seat does not answer"
    refute out =~ "build:fallback:130"
    assert log(dir) =~ "seat mix test in clone"
    refute log(dir) =~ "local mix"
  end

  @tag scenario: "deployment/FR-1676/S3"
  test "a check host that does not answer and room here: the run falls back here once, with build:fallback:130",
       %{
         tmp_dir: dir
       } do
    {out, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)}
      ])

    assert length(Regex.scan(~r/build:fallback:130/, out)) == 1, out

    assert log(dir) =~
             "local mix deps.get run fallback build none only 1\nlocal mix test run fallback"

    assert log(dir) =~ "local mix test run fallback build none only 1\n"

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             ~r/Z .*work the check host gate@seat does not answer/
  end

  test "a fallback fetches the deps here once per mix.lock", %{tmp_dir: dir, work: work} do
    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)}
    ]

    {_, 0} = mix(dir, ["test"], env)
    {_, 0} = mix(dir, ["test"], env)
    assert [_] = Regex.scan(~r/local mix deps.get/, log(dir))

    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 2}\n")
    {_, 0} = mix(dir, ["test"], env)
    assert [_, _] = Regex.scan(~r/local mix deps.get/, log(dir))
  end

  @tag scenario: "coding-loop/FR-1919/S7"
  test "a fallback runs on the deps of the mix.lock of its tree, never the shared deps the caller names",
       %{
         tmp_dir: dir,
         work: work
       } do
    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 1}\n")
    key = git(dir, ["-C", work, "hash-object", "mix.lock"])
    deps = Path.join(dir, "cache/demo/deps-#{key}/deps")

    {out, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)},
        {"MIX_DEPS_PATH", Path.join(dir, "shared-deps")}
      ])

    assert File.read!(Path.join(dir, "stub.log.deps")) == "deps.get #{deps}\ntest #{deps}\n", out
    assert File.dir?(deps)
  end

  # protects: the disk keeper calls a cache a run took up during its round fresh (deployment/FR-9393)
  test "a run marks the deps cache it takes as used now", %{tmp_dir: dir, work: work} do
    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)}
    ]

    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 1}\n")
    cache = Path.join(dir, "cache/demo/deps-#{git(dir, ["-C", work, "hash-object", "mix.lock"])}")
    {_, 0} = mix(dir, ["test"], env)

    now = System.os_time(:second)
    File.touch!(cache, now - 10 * 86_400)
    {_, 0} = mix(dir, ["test"], env)

    assert File.stat!(cache, time: :posix).mtime >= now
  end

  @tag scenario: "coding-loop/FR-12498/S4"
  test "the newest build on the mix.lock of main outlives the four newest, an older one of it does not",
       %{tmp_dir: dir, work: work} do
    older = cached_build(dir, "main1", "none", 1)
    main = cached_build(dir, "main2", "none", 2)
    [first | rest] = for n <- 3..6, do: cached_build(dir, "lane#{n}", "lane#{n}", n)
    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 2}\n")

    {out, 0} = mix(dir, ["lagrange.loop", "health"])

    assert File.dir?(main), out
    for build <- rest, do: assert(File.dir?(build), build)
    for build <- [older, first], do: refute(File.dir?(build), build)
    assert length(Path.wildcard(Path.join(dir, "cache/demo/build-*"))) == 5
  end

  @tag scenario: "coding-loop/FR-12294/S1"
  test "a loop command in a checkout past its build runs on that build, any other keeps the check of Mix",
       %{tmp_dir: dir, work: work} do
    env = [{"LAGRANGE_MIX_HOST", ""}, {"LAGRANGE_MIX_STAT", stat(dir, 79)}]
    lock = Path.join(work, "mix.lock")
    File.write!(lock, "%{\"dep\": 1}\n")
    sha = :crypto.hash(:sha256, File.read!(lock)) |> Base.encode16(case: :lower)
    File.mkdir_p!(Path.join(work, "deps"))
    File.write!(Path.join(work, "deps/.lagrange-lock"), sha <> "\n")
    built = Path.join(work, "_build/.lagrange-commit")

    ran = fn args ->
      File.write!(Path.join(dir, "stub.log"), "")
      {out, 0} = mix(dir, args, env)

      assert [line] =
               Regex.run(~r/^local mix (?!deps\.get).*(?= run (?:fallback|local-vm))/m, log(dir)),
             out

      String.replace_prefix(line, "local mix ", "")
    end

    answer = ["lagrange.loop", "answer", "run1", "ship it"]
    plain = Enum.join(answer, " ")
    unchecked = "do deps.loadpaths --no-deps-check + " <> plain

    assert ran.(answer) == plain
    File.write!(built, git(dir, ["-C", work, "rev-parse", "HEAD"]) <> "\n")
    assert ran.(answer) == plain

    File.write!(lock, "%{\"dep\": 2}\n")
    assert ran.(answer) == unchecked
    assert ran.(["test"]) == "test"

    File.write!(lock, "%{\"dep\": 1}\n")
    File.write!(built, String.duplicate("0", 40) <> "\n")
    assert ran.(answer) == unchecked
  end

  @tag scenario: "coding-loop/FR-1919/S8"
  test "the shim reclaims its own stale and part directories older than an hour before the disk test",
       %{
         tmp_dir: dir
       } do
    old = Path.join(dir, "cache/demo/build-x.part")
    stale = Path.join(dir, "cache/stale-1")
    fresh = Path.join(dir, "cache/demo/deps-y.part")
    for d <- [old, stale, fresh], do: File.mkdir_p!(Path.join(d, "f"))
    hour_ago = System.os_time(:second) - 7200

    for d <- [old, stale] do
      {_, 0} = System.cmd("touch", ["-d", "@#{hour_ago}", d])
    end

    {_, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)}
      ])

    refute File.exists?(old)
    refute File.exists?(stale)
    assert File.dir?(fresh)
  end

  @tag scenario: "coding-loop/FR-1919/S4"
  test "the fallback slots cap the runs here: one past the cap waits for a slot, then runs", %{
    tmp_dir: dir
  } do
    held = Path.join(dir, "held")

    holder =
      Task.async(fn ->
        System.cmd("flock", [
          Path.join(dir, "slots/slot-1"),
          "sh",
          "-c",
          ": > \"$0\"; sleep 3",
          held
        ])
      end)

    wait_for(held)

    {out, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)},
        {"LAGRANGE_MIX_LOCAL_SLOTS", "1"}
      ])

    assert length(
             Regex.scan(~r/all 1 fallback slots of this host are taken; this run waits/, out)
           ) == 1,
           out

    assert length(Regex.scan(~r/build:fallback:130/, out)) == 1, out
    assert log(dir) =~ "local mix test run fallback"
    Task.await(holder)
  end

  test "a mix started by a fallback run takes no second slot, and one whose run is gone waits", %{
    tmp_dir: dir
  } do
    held = Path.join(dir, "held")

    holder =
      Task.async(fn ->
        System.cmd("flock", [
          Path.join(dir, "slots/slot-1"),
          "sh",
          "-c",
          ": > \"$0\"; while [ -e \"$0\" ]; do sleep 0.1; done",
          held
        ])
      end)

    wait_for(held)

    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)},
      {"LAGRANGE_MIX_LOCAL_SLOTS", "1"},
      {"LAGRANGE_MIX_MAX_WAIT_S", "0"}
    ]

    {out, 0} = mix(dir, ["test"], [{"LAGRANGE_MIX_RUN", "fallback:#{System.pid()}"} | env])
    refute out =~ "fallback slots of this host are taken"
    assert log(dir) =~ "local mix test run fallback"

    {out, 75} = mix(dir, ["test"], [{"LAGRANGE_MIX_RUN", "fallback:99999999"} | env])
    assert out =~ "waited 0 s for a seat"
    File.rm!(held)
    Task.await(holder)
  end

  # Holds slot 1 as a run that started `age` seconds ago, until the returned file goes; `{pid, held, task}`.
  defp hold_slot(dir, age) do
    held = Path.join(dir, "held")
    slot = Path.join(dir, "slots/slot-1")
    start = DateTime.utc_now(:second) |> DateTime.add(-age) |> DateTime.to_iso8601()

    script =
      ~S(echo "$$ $2 mix gatehouse.land" > "$1"; exec 8< "$1"; flock 8; : > "$0") <>
        ~S(; while [ -e "$0" ]; do sleep 0.1; done)

    task = Task.async(fn -> System.cmd("sh", ["-c", script, held, slot, start]) end)
    wait_for(held)
    [pid | _] = slot |> File.read!() |> String.split()
    {pid, held, task}
  end

  defp one_slot(dir) do
    [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/pair-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)},
      {"LAGRANGE_MIX_LOCAL_SLOTS", "1"},
      {"LAGRANGE_MIX_MAX_WAIT_S", "0"}
    ]
  end

  # A build a seat sent, on the deps of the mix.lock whose key is `lock`; the work tree of the setup has none.
  defp cached_build(dir, name \\ "old", lock \\ "none", day \\ 1) do
    build = Path.join(dir, "cache/demo/build-#{name}-dev")
    File.mkdir_p!(Path.join(build, "_build/dev"))
    File.write!(Path.join(build, ".done"), "")
    File.ln_s!(Path.join(dir, "cache/demo/deps-#{lock}/deps"), Path.join(build, "deps"))
    File.touch!(build, {{2020, 1, day}, {0, 0, 0}})
    build
  end

  @tag scenario: "coding-loop/FR-2170/S1"
  test "a watch VM with busy seats runs on the older build and leaves the slot to another command",
       %{
         tmp_dir: dir
       } do
    env = one_slot(dir)
    {out, 75} = mix(dir, ["lagrange.loop", "watch"], env)

    assert out =~ "demo has no cached build here; this run waits" or
             out =~ "waited 0 s for a seat",
           out

    refute log(dir) =~ "local mix"

    build = cached_build(dir)
    watch = Task.async(fn -> mix(dir, ["lagrange.loop", "watch"], env) end)
    watching = Path.join(dir, "stub.log.watch")
    wait_for(watching)
    assert {_, 0} = System.cmd("flock", ["-n", Path.join(dir, "slots/slot-1"), "true"])

    {out, 0} = mix(dir, ["test"], env)
    assert out =~ "build:fallback:130", out
    assert File.exists?(watching)
    File.rm!(watching)

    {out, 0} = Task.await(watch)
    assert out =~ "the loop's VM runs on the cached build #{build}\n"
    assert log(dir) =~ "lagrange.loop watch run local-vm build #{build}/_build/dev only 1\n"
  end

  @tag scenario: ["coding-loop/FR-12498/S1", "coding-loop/FR-12498/S2"]
  test "a loop command with busy seats runs on the newest build of its own dependencies, never on another",
       %{tmp_dir: dir, work: work} do
    env = one_slot(dir)
    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 2}\n")
    lock = git(dir, ["-C", work, "hash-object", "mix.lock"])
    other = cached_build(dir, "other", "none", 9)

    {out, 75} = mix(dir, ["lagrange.loop", "gc"], env)

    assert out =~
             "demo has no cached build here with the dependencies of its mix.lock (deps-#{lock})"

    refute log(dir) =~ other

    cached_build(dir, "older", lock, 2)
    build = cached_build(dir, "fits", lock, 3)
    {out, 0} = mix(dir, ["lagrange.loop", "gc"], env)
    assert out =~ "the loop's VM runs on the cached build #{build}\n"
    assert log(dir) =~ "+ lagrange.loop gc run local-vm build #{build}/_build/dev only 1\n"
  end

  @tag scenario: "coding-loop/FR-12498/S3"
  test "a read-only command prefers its fresh own build, then one of its dependencies, and says when it has neither",
       %{tmp_dir: dir, work: work} do
    env = one_slot(dir)
    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 2}\n")
    lock = git(dir, ["-C", work, "hash-object", "mix.lock"])
    other = cached_build(dir, "other", "none", 9)

    {out, 0} = mix(dir, ["lagrange.loop", "status"], env)
    assert out =~ "no cached build of demo has the dependencies of its mix.lock (deps-#{lock})"
    assert log(dir) =~ "+ lagrange.loop status run local-vm build #{other}/_build/dev only 1\n"

    fits = cached_build(dir, "fits", lock, 3)
    {out, 0} = mix(dir, ["lagrange.loop", "status"], env)
    refute out =~ "lagrange-mix:"
    assert log(dir) =~ "+ lagrange.loop status run local-vm build #{fits}/_build/dev only 1\n"

    built = Path.join(work, "_build/.lagrange-commit")
    File.write!(built, git(dir, ["-C", work, "rev-parse", "HEAD"]) <> "\n")
    {out, 0} = mix(dir, ["lagrange.loop", "status"], env)
    refute out =~ "lagrange-mix:"
    assert log(dir) =~ "+ lagrange.loop status run local-vm build none only 1\n"

    File.write!(Path.join(dir, "stub.log"), "")
    File.write!(built, String.duplicate("0", 40) <> "\n")
    {out, 0} = mix(dir, ["lagrange.loop", "status"], env)
    refute out =~ "lagrange-mix:"
    assert log(dir) =~ "+ lagrange.loop status run local-vm build #{fits}/_build/dev only 1\n"
    refute log(dir) =~ "ssh"
  end

  @tag scenario: "coding-loop/FR-2170/S2"
  test "a read-only command starts at once with every slot taken, in or outside a work tree", %{
    tmp_dir: dir
  } do
    {_pid, held, holder} = hold_slot(dir, 600)
    outside = Path.join(dir, "outside")
    File.mkdir_p!(outside)
    env = [{"GIT_CEILING_DIRECTORIES", dir} | one_slot(dir)]

    for args <- [["lagrange.loop", "metrics"], ["help"]] do
      {out, 0} =
        System.cmd("bash", [@shim | args],
          cd: outside,
          stderr_to_stdout: true,
          env: mix_env(dir, env)
        )

      assert out == ""
      assert log(dir) =~ "local mix #{Enum.join(args, " ")} run local-vm build none only 1\n"
    end

    build = cached_build(dir)

    for sub <- ~w(status inbox metrics results roadmap log) do
      assert {"", 0} = mix(dir, ["lagrange.loop", sub], env)
      assert log(dir) =~ "+ lagrange.loop #{sub} run local-vm build #{build}/_build/dev only 1\n"
    end

    refute log(dir) =~ "ssh"
    File.rm!(held)
    Task.await(holder)
  end

  @tag scenario: "coding-loop/FR-2170"
  test "a prune of this machine asks no seat, holds no slot and runs on the older build at once",
       %{
         tmp_dir: dir
       } do
    {_pid, held, holder} = hold_slot(dir, 600)
    build = cached_build(dir)

    for task <- ~w(gatehouse.seat.prune gatehouse.lanes.prune) do
      assert {"", 0} = mix(dir, [task], one_slot(dir))
      assert log(dir) =~ "+ #{task} run local-vm build #{build}/_build/dev only 1\n"
    end

    refute log(dir) =~ "ssh"
    File.rm!(held)
    Task.await(holder)
  end

  @tag scenario: "coding-loop/FR-2170"
  test "a prune with no cached build runs here at once and never compiles into its caller's", %{
    tmp_dir: dir
  } do
    caller = Path.join(dir, "cache/other/build-old-dev/_build/dev")

    assert {_, 0} =
             mix(dir, ["gatehouse.lanes.prune"], [{"MIX_BUILD_PATH", caller} | one_slot(dir)])

    assert log(dir) =~ "local mix gatehouse.lanes.prune run fallback build none only 1\n"
    refute log(dir) =~ "ssh"
  end

  @tag scenario: "coding-loop/FR-2170"
  test "every timer's unit that may need a seat's build ends its run instead of waiting for one" do
    units =
      for path <- Path.wildcard(Path.join(@role, "templates/*.service.j2")),
          File.exists?(String.replace_suffix(path, ".service.j2", ".timer.j2")),
          text = with_includes(path),
          text =~ "mix lagrange.loop",
          do: {Path.basename(path, ".service.j2"), text}

    assert length(units) >= 6

    for {name, text} <- units do
      # The landing has hours of its own and waits for room (coding-loop/FR-12474).
      wait = if name == "lagrange-landing@", do: "{{ lagrange_landing_max_wait_s }}", else: "0"
      assert text =~ "\nEnvironment=LAGRANGE_MIX_MAX_WAIT_S=#{wait}\n", name
      assert text =~ ~r/^SuccessExitStatus=75$/m == (name != "lagrange-health"), name
    end
  end

  defp with_includes(path) do
    Regex.replace(~r/^{% include '([^']+)' %}$/m, File.read!(path), fn _, name ->
      File.read!(Path.join(Path.dirname(path), name))
    end)
  end

  @tag scenario: "coding-loop/FR-2171/S1"
  test "a slot past its lease is taken over, said and logged once, and its holder lives", %{
    tmp_dir: dir
  } do
    {pid, held, holder} = hold_slot(dir, 3 * 3600)
    {out, 0} = mix(dir, ["test"], one_slot(dir))

    line = "reclaimed slot 1 from #{pid} (mix gatehouse.land) after 3.0 h"
    assert length(String.split(out, line)) == 2, out
    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~ line <> "\n"
    assert log(dir) =~ "local mix test run fallback"

    assert File.read!(Path.join(dir, "slots/slot-1.1")) =~
             ~r/^\d+ \d{4}-\d\d-\d\dT[\d:]{8}Z mix test$/m

    assert {_, 0} = System.cmd("ps", ["-p", pid])
    File.rm!(held)
    assert {_, 0} = Task.await(holder)
  end

  @tag scenario: "coding-loop/FR-2171/S2"
  test "a slot within its lease is waited for and taken once its holder exits", %{tmp_dir: dir} do
    {_pid, held, holder} = hold_slot(dir, 600)
    {out, 75} = mix(dir, ["test"], one_slot(dir))
    refute out =~ "reclaimed"
    refute log(dir) =~ "local mix"

    waiting =
      Task.async(fn ->
        mix(
          dir,
          ["test"],
          List.keyreplace(
            one_slot(dir),
            "LAGRANGE_MIX_MAX_WAIT_S",
            0,
            {"LAGRANGE_MIX_MAX_WAIT_S", "60"}
          )
        )
      end)

    Process.sleep(1500)
    File.rm!(held)
    Task.await(holder)
    {out, 0} = Task.await(waiting, 60_000)
    assert out =~ "all 1 fallback slots of this host are taken; this run waits"
    refute out =~ "reclaimed"
    assert log(dir) =~ "local mix test run fallback"
  end

  # The setup as the role's task starts it: the script and its arguments after `sh -c`, with the shim as `mix`.
  defp setup_task(dir, steps, limit) do
    File.write!(Path.join(dir, "bin/mix"), "#!/bin/sh\nexec bash #{@shim} \"$@\"\n")
    repo = YamlElixir.read_from_file!(Path.join(@role, "tasks/repo.yml"))
    task = Enum.find(repo, &(&1["name"] =~ "Dependencies and setup run as the account"))

    assert [lookup, "sh", _path, "{{ lagrange_loop_setup_limit_s }}" | declared] =
             task["ansible.builtin.command"]["argv"] |> Enum.drop_while(&(&1 != "-c")) |> tl()

    assert lookup == "{{ lookup('ansible.builtin.file', 'lagrange-checkout-setup') }}"
    assert List.last(declared) == "mix lagrange.loop setup"
    script = File.read!(Path.join(@role, "files/lagrange-checkout-setup"))

    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_LOCAL_SLOTS", "1"},
      {"LAGRANGE_MIX_DISK_FLOOR_KB", "999999999999"}
    ]

    System.cmd("sh", ["-c", script, "sh", Path.join(dir, "work"), "#{limit}" | steps || declared],
      env: mix_env(dir, env),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "deployment/FR-12243/S1"
  test "with every slot taken and no room, a converge's setup starts at once and ends", %{
    tmp_dir: dir
  } do
    File.touch!(Path.join(dir, "slots/slot-1"))
    held = Path.join(dir, "held")

    holder =
      Task.async(fn ->
        System.cmd("flock", [
          Path.join(dir, "slots/slot-1"),
          "sh",
          "-c",
          ": > \"$0\"; while [ -e \"$0\" ]; do sleep 0.1; done",
          held
        ])
      end)

    wait_for(held)
    {out, code} = setup_task(dir, nil, 60)
    File.rm!(held)
    Task.await(holder)

    assert code == 0, out
    refute out =~ "this run waits"
    assert log(dir) =~ "local mix lagrange.loop setup run local-vm"
  end

  @tag scenario: "deployment/FR-12243/S2"
  test "a setup step past the limit is stopped and named, and a failing one names its exit", %{
    tmp_dir: dir
  } do
    {out, 124} = setup_task(dir, ["true", "sleep 30", "touch after"], 1)
    assert out =~ "the step 'sleep 30' ran past the setup's limit of 1 s"
    refute File.exists?(Path.join(dir, "work/after"))

    {out, 7} = setup_task(dir, ["exit 7", "touch after"], 5)
    assert out =~ "the step 'exit 7' exited 7"
  end

  @tag scenario: "coding-loop/FR-1919/S5"
  test "disk under the floor holds the fallback: the run waits and never runs here", %{
    tmp_dir: dir
  } do
    {out, 75} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)},
        {"LAGRANGE_MIX_DISK_FLOOR_KB", "999999999999"},
        {"LAGRANGE_MIX_MAX_WAIT_S", "1"}
      ])

    assert out =~ ~r/MB free, under the floor of \d+ MB; this run waits for the first free seat/
    assert out =~ "stopped"
    refute out =~ "build:fallback"
    refute log(dir) =~ "local mix"
  end

  @tag scenario: "coding-loop/FR-1919/S10"
  test "memory under the floor holds the fallback: the run waits, and starts once it frees", %{
    tmp_dir: dir
  } do
    meminfo = Path.join(dir, "meminfo")

    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)},
      {"LAGRANGE_MIX_MEMINFO", meminfo},
      {"LAGRANGE_MIX_MEM_FLOOR_KB", nil},
      {"LAGRANGE_MIX_MAX_WAIT_S", "1"}
    ]

    File.write!(meminfo, "MemTotal: 64000000 kB\nMemAvailable: 8388607 kB\n")
    {out, 75} = mix(dir, ["test"], env)

    assert out =~
             "this host has 8191 MB of memory available, under the floor of 8192 MB; this run waits"

    refute out =~ "build:fallback"
    refute log(dir) =~ "local mix"

    File.write!(meminfo, "MemTotal: 64000000 kB\nMemAvailable: 8388608 kB\n")
    {out, _} = mix(dir, ["test"], env)
    assert out =~ "build:fallback:130"
    assert log(dir) =~ "local mix"
  end

  # Fault-injection: priv/ansible/roles/loop_host/files/lagrange-mix - room_here without the case of $task
  # Caught-by: test/loop_host_mix_test.exs "a whole gate waits for its own memory floor, a small command does not"
  @tag scenario: ["deployment/FR-12303/S1", "deployment/FR-12303/S2", "deployment/FR-12303/S3"]
  test "a whole gate waits for its own memory floor, a small command does not", %{tmp_dir: dir} do
    meminfo = Path.join(dir, "meminfo")

    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)},
      {"LAGRANGE_MIX_MEMINFO", meminfo},
      {"LAGRANGE_MIX_MEM_FLOOR_KB", nil},
      {"LAGRANGE_MIX_GATE_FLOOR_KB", nil},
      {"LAGRANGE_MIX_MAX_WAIT_S", "1"}
    ]

    File.write!(meminfo, "MemAvailable: 12582912 kB\n")
    {out, 75} = mix(dir, ["gatehouse.run", "precommit"], env)
    assert out =~ "12288 MB of memory available, under the floor of 16384 MB"
    refute log(dir) =~ "local mix"

    {out, _} = mix(dir, ["compile"], env)
    assert out =~ "build:fallback:130"

    set = List.keystore(env, "LAGRANGE_MIX_GATE_FLOOR_KB", 0, {"LAGRANGE_MIX_GATE_FLOOR_KB", "0"})
    {out, _} = mix(dir, ["gatehouse.run", "precommit"], set)
    assert out =~ "build:fallback:130"

    File.write!(meminfo, "MemAvailable: 16777216 kB\n")
    {out, _} = mix(dir, ["gatehouse.run", "precommit"], env)
    assert out =~ "build:fallback:130"
  end

  @tag scenario: "coding-loop/FR-1919/S9"
  test "the seat's cleanup runs here at once under the disk floor, with no slot free", %{
    tmp_dir: dir
  } do
    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_STAT", stat(dir, 80)},
      {"LAGRANGE_MIX_LOCAL_SLOTS", "0"},
      {"LAGRANGE_MIX_DISK_FLOOR_KB", "999999999999"},
      {"LAGRANGE_MIX_MAX_WAIT_S", "0"}
    ]

    {out, 0} = mix(dir, ["gatehouse.seat.prune"], env)
    refute out =~ "under the floor"
    assert log(dir) =~ "local mix gatehouse.seat.prune run fallback"
  end

  defp pair(dir, busy) do
    [
      {"SECOND_STAT", stat(dir, busy)},
      {"LAGRANGE_MIX_HOST", "gate@seat gate@second"},
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/pair-ssh")},
      {"LAGRANGE_MIX_MAX_WAIT_S", "1"}
    ]
  end

  @tag scenario: "deployment/FR-1677/S3"
  test "a second check host refuses a fallback claim while its CPU is at its ceiling", %{
    tmp_dir: dir
  } do
    {out, 75} = mix(dir, ["test"], pair(dir, 80))

    assert out =~ "CPU 80.0% busy, at or over the fallback ceiling of 80%; the host is busy", out
    assert log(dir) =~ "ssh gate@second --fallback\n"
    refute log(dir) =~ "seat mix"
    refute log(dir) =~ "local mix"
    refute out =~ "build:fallback"
  end

  @refused_seat "every seat of demo on gate@seat is busy (all 1 lane-gate seats of demo are busy: seat 1)"
  @refused_second "every seat of demo on gate@second is busy (CPU 80.0% busy, at or over the fallback ceiling " <>
                    "of 80%; the host is busy)"

  @tag scenario: "coding-loop/FR-1919/S11"
  test "the wait and the log row carry the refusal of each check host", %{tmp_dir: dir} do
    {out, 75} = mix(dir, ["test"], pair(dir, 80))
    assert out =~ "lagrange-mix: #{@refused_seat}; #{@refused_second} and ", out
    assert out =~ ~r/^lagrange-mix: .*; this run waits for the first free seat$/m

    {out, 0} = mix(dir, ["test"], [{"LAGRANGE_MIX_STAT", stat(dir, 79)} | pair(dir, 80)])
    assert out =~ "build:fallback:130 #{@refused_seat}; #{@refused_second}\n", out

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             "work #{@refused_seat}; #{@refused_second} on 130\n"
  end

  @tag scenario: "coding-loop/FR-1919/S12"
  test "a refusal of several lines is one row of the log", %{tmp_dir: dir, work: work} do
    bin = Path.join(dir, "lines")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "git"), """
    #!/bin/sh
    case "$1" in
      bundle) printf "fatal: ambiguous argument 'x'\\nUse '--' to separate paths\\n'git <command>'\\n" >&2; exit 128 ;;
    esac
    exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(Path.join(bin, "git"), 0o755)
    path = bin <> ":" <> (dir |> mix_env([]) |> List.keyfind("PATH", 0) |> elem(1))
    {out, 0} = mix(dir, ["test"], [{"PATH", path}, {"LAGRANGE_MIX_STAT", stat(dir, 79)}])

    assert out =~ "build:fallback:130 no bundle of #{work}: fatal: ambiguous argument 'x'\n"

    assert [row] =
             dir
             |> Path.join("state/lagrange/build-fallback.log")
             |> File.read!()
             |> String.split("\n", trim: true)

    assert row =~ ~r/Z .*work no bundle of .*: fatal: ambiguous argument 'x' on 130$/
  end

  @tag scenario: "coding-loop/FR-1919/S6"
  test "a second check host takes the fallback run under its ceiling, said and logged once", %{
    tmp_dir: dir
  } do
    {out, 3} = mix(dir, ["test"], pair(dir, 79))

    assert [_] =
             Regex.scan(
               ~r/build:fallback:gate@second every seat of demo on gate@seat is busy/,
               out
             ),
           out

    assert log(dir) =~ "seat mix test in clone"
    refute log(dir) =~ "local mix"

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             "work #{@refused_seat} on gate@second\n"
  end

  @tag scenario: "testing/FR-9162/S4"
  test "a fallback run gets the quota of the host bound, a primary run none", %{tmp_dir: dir} do
    bound = [{"LANE_GATE_FALLBACK_CPU_MAX_PCT", "85"}]
    {out, 3} = mix(dir, ["test"], pair(dir, 79) ++ bound)

    {n, 0} = System.cmd("nproc", [])
    quota = max(6 * String.to_integer(String.trim(n)), 100)
    assert log(dir) =~ "quota #{quota}%\n"

    assert out =~
             "a fallback run at CPU 79.0% busy gets a quota of #{quota}%, under the host bound of 85%",
           out

    File.write!(Path.join(dir, "stub.log"), "")
    {_out, 3} = mix(dir, ["test"], bound)
    assert log(dir) =~ "seat mix test in clone"
    refute log(dir) =~ "quota"
  end

  @tag scenario: "deployment/FR-1676/S4"
  test "the loop VM runs here on a build the seat made for its tree, fetched once", %{
    tmp_dir: dir
  } do
    {out, 0} = mix(dir, ["lagrange.loop", "health"])
    assert log(dir) =~ "seat mix compile in clone env none deps none\n", out
    assert [build] = Path.wildcard(Path.join(dir, "cache/demo/build-*-dev"))
    assert File.read!(Path.join(build, "_build/dev/lib/app/ebin/a.beam")) == "beam\n"
    assert File.read!(Path.join(build, "_build/dev/lib/dep/include/h.hrl")) == "hrl\n"
    assert File.read!(Path.join(build, "_build/dev/lib/app/priv/tool")) == "tool\n"

    assert log(dir) =~
             "local mix do deps.loadpaths --no-deps-check --no-compile + lagrange.loop health " <>
               "run local-vm build #{build}/_build/dev only 1\n"

    File.write!(Path.join(dir, "stub.log"), "")
    {_, 0} = mix(dir, ["lagrange.loop", "health"])
    refute log(dir) =~ "seat mix"
  end

  @tag scenario: "deployment/FR-9365/S4"
  test "with LAGRANGE_MIX_COMMITTED the loop VM runs the tree of HEAD and never reads the work tree",
       %{
         tmp_dir: dir,
         work: work
       } do
    git = Path.join(dir, "bin/git")
    real = System.find_executable("git")
    File.write!(git, "#!/bin/sh\necho \"git $*\" >> \"$STUB_LOG.git\"\nexec #{real} \"$@\"\n")
    File.chmod!(git, 0o755)

    {out, 0} = mix(dir, ["lagrange.loop", "health"], [{"LAGRANGE_MIX_COMMITTED", "1"}])

    calls = File.read!(Path.join(dir, "stub.log.git"))
    refute calls =~ "-C #{work} add", out
    tree = git(dir, ["-C", work, "rev-parse", "HEAD^{tree}"])
    build = Path.join(dir, "cache/demo/build-#{tree}-dev")
    assert log(dir) =~ "lagrange.loop health run local-vm build #{build}/_build/dev only 1\n", out
  end

  @tag scenario: "deployment/FR-1677/S1"
  test "a repeated compile of the same tree and main runs on the seat again and brings its build back",
       %{
         tmp_dir: dir
       } do
    for _ <- 1..3 do
      Enum.each(Path.wildcard(Path.join(dir, "cache/demo/build-*-dev")), &File.rm_rf!/1)
      File.write!(Path.join(dir, "stub.log"), "")
      {out, 0} = mix(dir, ["lagrange.loop", "health"])
      assert log(dir) =~ "seat mix compile in clone", out
      assert [_build] = Path.wildcard(Path.join(dir, "cache/demo/build-*-dev"))
    end
  end

  @tag scenario: "deployment/FR-1677/S1"
  test "a seat whose result tar is empty is said as such, before the build is read", %{
    tmp_dir: dir
  } do
    {out, 1} =
      mix(dir, ["lagrange.loop", "health"], [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/mute-ssh")}])

    assert out =~ "lagrange-mix: the seat on gate@seat sent no result: its stdout was empty\n"
    assert out =~ "lagrange-mix: the seat sent no build\n"
    refute out =~ "tar (child)"
  end

  @tag scenario: "deployment/FR-1676/S4"
  test "the lane push and the cheap hand-back run here on a seat build, in this checkout on its branch",
       %{tmp_dir: dir} do
    for args <- [["gatehouse.lane.push"], ["gatehouse.handback", "--cheap"]] do
      Enum.each(Path.wildcard(Path.join(dir, "cache/demo/build-*-dev")), &File.rm_rf!/1)
      File.write!(Path.join(dir, "stub.log"), "")
      {out, 0} = mix(dir, args)
      assert log(dir) =~ "seat mix compile in clone env none deps none\n", out
      refute log(dir) =~ "seat mix #{hd(args)}"

      assert log(dir) =~
               ~r/^local mix do deps\.loadpaths --no-deps-check --no-compile \+ #{Enum.join(args, " ")} run local-vm build /m
    end
  end

  @tag scenario: "coding-loop/FR-12438/S4"
  test "a landing runs here on a seat build and never on the seat", %{tmp_dir: dir} do
    for args <- [["gatehouse.hotfix.land", "lane/one"], ["lagrange.ship", "lane/one"]] do
      Enum.each(Path.wildcard(Path.join(dir, "cache/demo/build-*-dev")), &File.rm_rf!/1)
      File.write!(Path.join(dir, "stub.log"), "")
      {out, 0} = mix(dir, args)
      assert log(dir) =~ "seat mix compile in clone env none deps none\n", out
      refute log(dir) =~ "seat mix #{hd(args)}"
      assert log(dir) =~ "+ #{Enum.join(args, " ")} run local-vm build "
    end
  end

  @tag scenario: "coding-loop/FR-2130/S1"
  test "every loop VM on a seat build loads its paths with no deps check, so none takes the build lock",
       %{
         tmp_dir: dir
       } do
    for args <- [["lagrange.loop", "health"], ["lagrange.loop", "run", "--loop"]] do
      File.write!(Path.join(dir, "stub.log"), "")
      {out, 0} = mix(dir, args)

      assert log(dir) =~
               ~r/^local mix do deps\.loadpaths --no-deps-check --no-compile \+ #{Enum.join(args, " ")} run local-vm build /m,
             out
    end
  end

  @tag scenario: "deployment/FR-1676/S4"
  test "a build a running loop VM holds is never evicted, an unheld old one is", %{tmp_dir: dir} do
    cache = Path.join(dir, "cache/demo")

    olds =
      for n <- 1..5 do
        old = Path.join(cache, "build-old#{n}-dev")
        File.mkdir_p!(Path.join(old, "_build/dev"))
        File.write!(Path.join(old, ".done"), "")
        File.touch!(old, {{2020, 1, n}, {0, 0, 0}})
        old
      end

    [held | _] = olds
    done = Path.join(held, ".done")

    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        args: ["-c", "exec 9< \"$0\"; flock -s 9; echo held; exec sleep 30", done]
      ])

    assert_receive {^port, {:data, "held\n"}}, 10_000

    {out, 0} = mix(dir, ["lagrange.loop", "health"])

    assert File.dir?(held), out
    refute File.dir?(Enum.at(olds, 1))
    assert log(dir) =~ "build held\n"
  end

  @tag scenario: "deployment/FR-1677/S2"
  test "seats prints the seats a light run could take now, none under the idle core floor", %{
    tmp_dir: dir
  } do
    env = @git_env ++ [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")}]

    seats = fn load ->
      System.cmd("bash", [@gate, "demo", "seats"],
        env: [{"LAGRANGE_LANE_GATE_LOADAVG", load} | env]
      )
    end

    assert seats.(Path.join(dir, "loadavg")) == {"lane-gate: 1 of 1 seats of demo free\n", 0}
    assert seats.(Path.join(dir, "load-high")) == {"lane-gate: 0 of 1 seats of demo free\n", 0}

    File.mkdir_p!(Path.join(dir, "logs/lane-gate-demo-1.lock"))
    assert seats.(Path.join(dir, "loadavg")) == {"lane-gate: 0 of 1 seats of demo free\n", 0}
  end

  @tag scenario: "deployment/FR-1677/S1"
  test "a mix gate refuses a detach and a SPEC that is not base64", %{tmp_dir: dir} do
    env = @git_env ++ [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "gate.env")}]
    {out, 2} = System.cmd("bash", [@gate, "demo", "mix:a+b"], env: env, stderr_to_stdout: true)
    assert out =~ "names no mix command"

    {out, 2} =
      System.cmd("bash", [@gate, "demo", "mix:YQ", "--detach"], env: env, stderr_to_stdout: true)

    assert out =~ "a mix gate runs attached"
  end

  @tag scenario: "deployment/FR-1676/S5"
  test "the role writes the first check host and the key into the mix's settings, and links it first on PATH",
       %{
         tmp_dir: dir
       } do
    dest = Path.join(dir, "mix.env")

    {out, 0} =
      System.cmd(
        @render,
        [
          Path.join(@role, "templates/lagrange-mix.env.j2"),
          dest,
          "@" <> Path.join(@role, "defaults/main.yml")
        ] ++
          [
            JSON.encode!(%{
              "lagrange_loop_owner" => %{"name" => "looper"},
              "lagrange_loop_check_hosts" => [
                %{"host" => "gate@178.0.0.1", "repos" => ["lagrange"]},
                %{"host" => "gate@130.0.0.1", "repos" => ["lagrange"]}
              ]
            })
          ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert File.read!(dest) =~ "LAGRANGE_MIX_HOST=\"gate@178.0.0.1 gate@130.0.0.1\"\n", out
    assert File.read!(dest) =~ "LAGRANGE_MIX_CPU_CEIL_PCT=80\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_LOCAL_SLOTS=\"\"\n"

    assert File.read!(dest) =~
             "LAGRANGE_MIX_SLOT_DIR=/run/lagrange-mix\nLAGRANGE_MIX_SLOT_MAX_S=7200\n"

    assert File.read!(dest) =~ "LAGRANGE_MIX_REPOS=\"lagrange\"\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_KEY=/etc/lagrange/check-host.key\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_REAL=/usr/local/bin/mix\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_WARM_SEED=/home/looper/loops/_loop/warm\n"

    tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/nobuild.yml"))
    links = for t <- tasks, f = t["ansible.builtin.file"], f["state"] == "link", do: f["dest"]

    assert links == [
             "{{ lagrange_loop_mix_link }}",
             "{{ lagrange_hex_homes[item] }}/.local/bin/mix"
           ]

    main = YamlElixir.read_from_file!(Path.join(@role, "tasks/main.yml"))

    assert Enum.find(main, &(&1["ansible.builtin.import_tasks"] == "nobuild.yml"))["when"] ==
             "lagrange_check_hosts | length > 0"

    defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
    assert defaults["lagrange_loop_mix_link"] == "/usr/local/sbin/mix"
  end

  @tag scenario: "deployment/FR-1676/S5"
  test "a host converged from a fleet gets the mix of its check host, with the fleet key", %{
    tmp_dir: dir
  } do
    path = Path.join(dir, "fleet.exs")

    File.write!(
      path,
      inspect(%{
        hosts: [
          %{name: "loop", ssh: "dev1@10.0.0.1", role: :loop, products: ["lagrange", "resher"]},
          %{name: "check", ssh: "gate@178.0.0.1", role: :check, products: ["lagrange"]}
        ]
      })
    )

    {:ok, fleet} = LagrangeHost.Fleet.read(path)
    {:ok, derived} = LagrangeHost.Fleet.derive(fleet, "loop")
    fleet_vars = %{"lagrange_fleet" => Map.new(derived, fn {k, v} -> {to_string(k), v} end)}

    main = YamlElixir.read_from_file!(Path.join(@role, "tasks/main.yml"))
    nobuild = Enum.find(main, &(&1["ansible.builtin.import_tasks"] == "nobuild.yml"))["when"]
    probe = Path.join(dir, "when.j2")
    File.write!(probe, "{{ (#{nobuild}) | to_json }}")

    hand = %{"lagrange_loop_check_hosts" => [%{"host" => "gate@1.2.3.4", "repos" => ["x"]}]}

    for {vars, expected} <- [{fleet_vars, "true"}, {hand, "true"}, {%{}, "false"}] do
      assert render(probe, Path.join(dir, "when.out"), vars) == expected, inspect(vars)
    end

    env =
      render(
        Path.join(@role, "templates/lagrange-mix.env.j2"),
        Path.join(dir, "mix.env"),
        Map.put(fleet_vars, "lagrange_loop_owner", %{"name" => "looper"})
      )

    assert env =~ "LAGRANGE_MIX_HOST=\"gate@178.0.0.1\"\n"
    assert env =~ "LAGRANGE_MIX_REPOS=\"lagrange\"\n"
    assert env =~ "LAGRANGE_MIX_KEY=/etc/lagrange/fleet.key\n"
  end

  # On 2026-12-01 RESHER loop tasks parked as "the gate failed and named no step, a harness fault": the pre-commit
  # hook's `mix gatehouse.run precommit --tree T` went through this shim, the seat recorded a green verdict in its
  # own clone, and the hook found no green row on T here and exited 75.
  @tag scenario: "testing/FR-1609/S3"
  test "a gate the seat ran records its new verdict rows here, never older rows of the seat", %{
    tmp_dir: dir,
    work: work
  } do
    seat = Path.join(dir, "clone/.git/gatehouse/verdicts.jsonl")
    File.mkdir_p!(Path.dirname(seat))
    File.write!(seat, ~s({"gate":"precommit","status":"failed","tree":"old"}\n))
    tree = git(dir, ["-C", work, "write-tree"])

    {out, 0} = mix(dir, ["gaterun", "precommit", "--tree", tree])

    record = Path.join(work, ".git/gatehouse/verdicts.jsonl")
    assert File.exists?(record), out

    assert File.read!(record) ==
             ~s({"gate":"precommit","status":"passed","tree":"#{tree}","host":"gate@seat"}\n)
  end

  test "a branch 1600 commits past main sends under 5 MB on its second run", %{
    tmp_dir: dir,
    work: work
  } do
    stream =
      for n <- 1..1600, into: "" do
        blob = :crypto.strong_rand_bytes(4096)

        "commit refs/heads/stand\ncommitter t <t@localhost> #{n} +0000\ndata 1\nx\n" <>
          if(n == 1, do: "from refs/heads/main\n", else: "") <>
          "M 100644 inline big/#{n}\ndata #{byte_size(blob)}\n" <> blob <> "\n"
      end

    path = Path.join(dir, "stand.fi")
    File.write!(path, stream)
    {_, 0} = System.cmd("sh", ["-c", "git -C '#{work}' fast-import --quiet < '#{path}'"])
    git(dir, ["-C", work, "checkout", "-q", "stand"])
    env = [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/sizing-ssh")}]

    for _ <- 1..2, do: {_, 3} = mix(dir, ["test"], env)

    [first, second] =
      Path.join(dir, "stub.log.sizes")
      |> File.read!()
      |> String.split()
      |> Enum.map(&String.to_integer/1)

    assert first > 5_000_000
    assert second < 5_000_000
    assert [_, _] = Regex.scan(~r/seat mix test in clone/, log(dir))
  end

  test "a seat that lacks the newest base gets the bundle over the merge base with main, once", %{
    tmp_dir: dir,
    work: work
  } do
    git(dir, ["-C", work, "checkout", "-q", "-b", "side"])
    git(dir, ["-C", work, "commit", "-q", "-m", "only here"])
    git(dir, ["-C", work, "checkout", "-q", "-b", "feature"])
    git(dir, ["-C", work, "branch", "-q", "--set-upstream-to=side"])

    {out, 3} = mix(dir, ["test"])

    assert out =~ "does not hold"

    assert [_] =
             Regex.scan(~r/the seat lacks the base [0-9a-f]+; the run sends its bundle over/, out)

    assert log(dir) =~ "seat mix test in clone"
  end

  test "a run killed while it waits on its seat leaves no temporary directory", %{tmp_dir: dir} do
    tmp = Path.join(dir, "tmp")
    File.mkdir_p!(tmp)
    pidfile = Path.join(dir, "shim.pid")
    env = mix_env(dir, [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/hung-ssh")}, {"TMPDIR", tmp}])

    run =
      Task.async(fn ->
        System.cmd("bash", ["-c", "bash \"$0\" test & echo $! > #{pidfile}; wait $!", @shim],
          cd: Path.join(dir, "work"),
          env: env,
          stderr_to_stdout: true
        )
      end)

    hung = Path.join(dir, "stub.log.hung")
    assert Enum.any?(1..200, fn _ -> File.exists?(hung) or Process.sleep(50) == :never end)
    assert [_] = File.ls!(tmp)

    pid = pidfile |> File.read!() |> String.trim() |> String.to_integer()
    assert pid > 0
    {_, 0} = System.cmd("kill", ["-TERM", Integer.to_string(pid)])
    {out, status} = Task.await(run, 10_000)

    assert status == 143, out
    assert File.ls!(tmp) == []
  end

  defp asks(dir) do
    case File.read(Path.join(dir, "stub.log.asks")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      _ -> []
    end
  end

  @tag scenario: "coding-loop/FR-2253/S1"
  test "a prepush on a refusing check host ends in seconds", %{tmp_dir: dir} do
    # a route that waited would end by the 5 s wait bound with another status, not 69
    {out, status} =
      mix(dir, ["prepush"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/refuse-ssh")},
        {"LAGRANGE_MIX_HOST", "gate@10.0.0.9"},
        {"LAGRANGE_MIX_POLL_S", "30"},
        {"LAGRANGE_MIX_MAX_WAIT_S", "5"}
      ])

    assert status == 69, out
    assert asks(dir) == ["asked"]

    assert out =~
             "refuses this host's key (publickey); fix: authorize the public half of LAGRANGE_MIX_KEY",
           out

    refute out =~ "waits for the first free seat"

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             ~r/Z .* build:refused:gate@10.0.0.9 publickey\n/
  end

  @tag scenario: "coding-loop/FR-2253/S2"
  test "a refusing primary is skipped for the next host", %{tmp_dir: dir} do
    {out, 3} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/refuse-primary-ssh")},
        {"LAGRANGE_MIX_HOST", "gate@seat gate2@seat"}
      ])

    assert out =~ "gate@seat refuses this host's key (publickey)", out
    assert log(dir) =~ "seat mix test in clone"
    assert Enum.count(asks(dir), &(&1 == "asked gate@seat")) == 1
    assert "asked gate2@seat" in asks(dir)
  end

  test "a check host whose git-shell refuses the gate command is refused, never a red gate", %{
    tmp_dir: dir
  } do
    {out, status} =
      mix(dir, ["prepush"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/refuse-ssh")},
        {"REFUSE_TEXT", "fatal: unrecognized command 'lagrange-lane-gate demo mix:abc'"},
        {"REFUSE_EXIT", "128"},
        {"LAGRANGE_MIX_HOST", "gate@10.0.0.9"},
        {"LAGRANGE_MIX_MAX_WAIT_S", "5"}
      ])

    assert status == 69, out
    assert out =~ "refuses this host's key (git-shell)", out
    assert out =~ "with restrict", out

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             "build:refused:gate@10.0.0.9 git-shell"
  end

  test "a mix inside a lane-gate seat run runs here with the real mix, never back to a seat", %{
    tmp_dir: dir
  } do
    {out, 0} = mix(dir, ["test"], [{"LANE_GATE_EXIT", Path.join(dir, "exit")}])
    assert log(dir) =~ "local mix test run", out
    refute log(dir) =~ "ssh"
  end

  @tag scenario: "coding-loop/FR-2253/S3"
  test "a light gate runs here at once when its only host refuses", %{tmp_dir: dir} do
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), Path.join(dir, "cache/warm/demo")])

    {out, 0} =
      mix(dir, ["format", "--check-formatted"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/refuse-ssh")},
        {"REFUSE_TEXT", "Host key verification failed."},
        {"LAGRANGE_MIX_STAT", stat(dir, 79)},
        {"LAGRANGE_MIX_POLL_S", "30"}
      ])

    assert out =~ "refuses this host's key (host-key)", out
    assert out =~ "the light run goes to the warm checkout", out
    refute out =~ "waits for the first free seat"
    assert log(dir) =~ "local mix format --check-formatted run local"

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             "build:refused:gate@seat host-key"
  end

  defp render(src, dest, vars) do
    {out, status} =
      System.cmd(
        @render,
        [src, dest, "@" <> Path.join(@role, "defaults/main.yml"), JSON.encode!(vars)],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end
end
