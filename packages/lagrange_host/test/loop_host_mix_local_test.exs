# protects: deployment/FR-2022 a light gate the check host answers busy runs at once in the warm checkout of the loop
# host, niced, one at a time per repository, its verdict rows naming host=local; a heavy gate and a run whose mix.lock
# differs from the warm checkout's wait for a seat as before; coding-loop/FR-1919 the local run, too, starts only while
# this host's CPU is under its ceiling; deployment/FR-9364 a command of the source tree alone runs at once in the
# caller's tree on its own build, with no seat and no compile; deployment/FR-12240 the warm checkout is made on its first
# use from the loop's seed, follows a moved mix.lock, goes unused, and never touches the caller's repository or build; deployment/FR-12273 the export
# of the gate's rules and a commit without code run in the caller's tree; deployment/FR-12263 a mix the run in the warm checkout
# starts there runs beside it, with no seat and no second turn
defmodule LagrangeHost.LoopHostMixLocalTest do
  use ExUnit.Case, async: true

  @moduletag :flock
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
    echo "build ${MIX_BUILD_ROOT:-none} git ${GIT_DIR:-none}" >> "$STUB_LOG"
    [ "$1" != gaterun ] || echo "base $(git rev-parse main)" >> "$STUB_LOG"
    [ "$1" != nests ] || { bash "$SHIM" deps.unlock --check-unused; exit $?; }
    if [ "$1" = run ]; then
      seed=; case "$*" in *seed_slot*) seed=1 ;; esac
      while [ "$1" != -- ]; do shift; done
      [ -z "$seed" ] || { mkdir -p "$3/deps/${2##*/}"; exit 0; }
      : > "$2"
      exit 4
    fi
    case "$1" in
      gitinit) git init -q "$2"; exit 0 ;;
      deps.get) sleep "${STUB_FETCH_S:-0}"; mkdir -p "${MIX_DEPS_PATH:-deps}/fetched"; exit 0 ;;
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

  defp mix(dir, args, env, cwd \\ nil) do
    bin = Path.join(dir, "bin")

    System.cmd("bash", [@shim | args],
      cd: cwd || Path.join(dir, "work"),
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
            {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "none")},
            {"LAGRANGE_MIX_CONF", Path.join(dir, "none.env")},
            {"LAGRANGE_MIX_HOST", "gate@seat"},
            {"LAGRANGE_MIX_REAL", Path.join(bin, "warm-mix")},
            {"LAGRANGE_MIX_CACHE", Path.join(dir, "cache")},
            {"LAGRANGE_MIX_SSH", Path.join(bin, "busy-ssh")},
            {"LAGRANGE_MIX_POLL_S", "1"},
            {"LAGRANGE_MIX_STAT", stat(dir, 80)},
            {"LAGRANGE_MIX_SLOT_DIR", Path.join(dir, "slots")},
            {"LAGRANGE_MIX_DISK_FLOOR_KB", "0"},
            {"LAGRANGE_MIX_MEM_FLOOR_KB", "0"},
            {"LANE_GATE_EXIT", nil},
            {"LANE_GATE_RUN", nil},
            {"LAGRANGE_MIX_RUN", nil},
            {"MIX_DEPS_PATH", nil},
            {"MIX_BUILD_PATH", nil},
            {"MIX_BUILD_ROOT", nil},
            {"LAGRANGE_MIX_RUN", nil},
            {"GATEHOUSE_LOCAL_ONLY", nil},
            {"CLAUDECODE", nil},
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
             "every seat of demo on gate@seat is busy (all 1 lane-gate seats of demo are busy: seat 1); the light run goes to the warm checkout",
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

  @tag scenario: "deployment/FR-2022/S5"
  test "a gate in the warm checkout compares with the sender's main, not the one it was cloned with",
       %{tmp_dir: dir, work: work, warm: warm} do
    cloned = git(dir, ["-C", warm, "rev-parse", "main"])
    git(dir, ["-C", work, "commit", "-q", "--allow-empty", "-m", "landed"])
    git(dir, ["-C", work, "push", "-q", "origin", "HEAD:main"])
    landed = git(dir, ["-C", work, "rev-parse", "HEAD"])
    git(dir, ["-C", work, "commit", "-q", "--allow-empty", "-m", "mine"])

    {out, 0} = mix(dir, ["gaterun", "tree1"], [{"LAGRANGE_MIX_STAT", stat(dir, 79)}])

    assert out =~ "the light run goes to the warm checkout", out
    assert log(dir) =~ "base #{landed}\n"
    assert git(dir, ["-C", warm, "rev-parse", "main"]) == cloned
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

    assert out =~
             "another local run of demo holds #{warm}; this run waits for it or the first free seat",
           out

    assert log(dir) =~ "warm mix gaterun tree2 in demo"
    Task.await(holder)
  end

  @tag scenario: "deployment/FR-2022/S3"
  test "a run that waits on the warm checkout lock takes a seat that frees first", %{
    tmp_dir: dir,
    warm: warm
  } do
    lock = Path.join(warm, ".git/lagrange-mix-local.lock")
    held = Path.join(dir, "held")
    free = Path.join(dir, "free")

    hold = ~S"""
    exec 7>> "$0"; flock 7; : > "$1"; i=0
    while [ ! -e "$2" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i + 1)); done
    """

    holder = Task.async(fn -> System.cmd("sh", ["-c", hold, lock, held, free]) end)
    wait_for(held)

    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_STAT", stat(dir, 79)}])

    File.write!(free, "")
    Task.await(holder)
    assert out =~ "another local run of demo holds #{warm}", out
    assert log(dir) =~ "seat mix test"
    refute log(dir) =~ "warm mix"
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

  defp loop_built(dir) do
    beam = Path.join(dir, "root/dev/lib/lagrange_loop/ebin/Elixir.Lagrange.Loop.Warm.beam")
    File.mkdir_p!(Path.dirname(beam))
    File.write!(beam, "")
    File.mkdir_p!(Path.join(dir, "seeds"))

    [
      {"MIX_BUILD_ROOT", Path.join(dir, "root")},
      {"LAGRANGE_MIX_WARM_SEED", Path.join(dir, "seeds")},
      {"LAGRANGE_MIX_STAT", stat(dir, 79)},
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/always-busy-ssh")}
    ]
  end

  @tag scenario: "deployment/FR-12242/S3"
  test "a git init a command runs under a linked worktree's hook leaves the shared repository a work tree",
       %{tmp_dir: dir, work: work} do
    linked = Path.join(dir, "linked")
    git(dir, ["-C", work, "worktree", "add", "-q", "--detach", linked])
    hook = [{"GIT_DIR", Path.join(work, ".git/worktrees/linked")}, {"LANE_GATE_RUN", "1"}]

    {_, 0} = mix(dir, ["gitinit", Path.join(dir, "elsewhere")], hook)

    assert File.dir?(Path.join(dir, "elsewhere/.git"))
    assert git(dir, ["config", "--file", Path.join(work, ".git/config"), "core.bare"]) == "false"
  end

  @tag scenario: "deployment/FR-2022/S1"
  test "a mix a local run starts with its own database server stays beside it, no seat asked",
       %{tmp_dir: dir} do
    child = [{"LAGRANGE_MIX_RUN", "local:7"}, {"PGHOST", "127.0.0.1"}]

    assert {_, 3} = mix(dir, ["test"], child)
    assert log(dir) =~ "warm mix test in work"
    refute log(dir) =~ "seat mix"

    File.write!(Path.join(dir, "stub.log"), "")
    {_, _} = mix(dir, ["test"], tl(child) ++ [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/ssh")}])
    refute log(dir) =~ "warm mix test in work"
  end

  @tag scenario: "deployment/FR-12263/S1"
  test "a mix the run in the warm checkout starts runs beside it, no seat asked", %{tmp_dir: dir} do
    assert {_, 3} =
             mix(dir, ["nests"], [{"LAGRANGE_MIX_STAT", stat(dir, 79)}, {"SHIM", @shim}])

    assert log(dir) =~ "warm mix deps.unlock --check-unused in demo nice 19 run local"
    refute log(dir) =~ "seat mix"
  end

  @tag scenario: "deployment/FR-12263/S2"
  test "a mix outside the warm checkout, or of a run that ended, asks for a seat", %{
    tmp_dir: dir,
    warm: warm
  } do
    ssh = {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/ssh")}

    assert {_, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_RUN", "local:#{System.pid()}"}, ssh])
    assert log(dir) =~ "seat mix test"

    File.write!(Path.join(dir, "stub.log"), "")

    assert {_, 3} =
             mix(dir, ["test"], [{"LAGRANGE_MIX_RUN", "local:99999999"}, ssh], warm)

    assert log(dir) =~ "seat mix test"
  end

  @tag scenario: "deployment/FR-12240/S1"
  test "the first busy light run makes the warm checkout from the loop's seed, apart from the caller's",
       %{
         tmp_dir: dir,
         work: work,
         warm: warm
       } do
    File.rm_rf!(Path.dirname(warm))
    head = git(dir, ["-C", work, "rev-parse", "HEAD"])

    hook = [
      {"GIT_DIR", Path.join(work, ".git")},
      {"GIT_INDEX_FILE", Path.join(work, ".git/index")}
    ]

    {out, 0} = mix(dir, ["gaterun", "tree1"], loop_built(dir) ++ hook)

    assert out =~
             "the warm checkout #{warm} is being filled; this run waits for the first free seat"

    assert out =~ "the light run goes to the warm checkout #{warm}", out
    assert File.ls!(Path.join(warm, "deps")) == ["seeds"]

    assert log(dir) =~
             "warm mix gaterun tree1 in demo nice 19 run local only 1\nbuild none git none\n"

    assert File.read!(Path.join(work, "lib/a.ex")) == "formatted\n"
    assert git(dir, ["-C", work, "rev-parse", "HEAD"]) == head
    assert git(dir, ["-C", work, "symbolic-ref", "--short", "HEAD"]) == "main"
    assert git(dir, ["-C", warm, "status", "--short"]) == ""
    assert File.regular?(Path.join(warm, ".git/objects/info/alternates"))
  end

  @tag scenario: "deployment/FR-12240/S2"
  test "a made checkout follows the mix.lock of main, its deps fetched without a seed", %{
    tmp_dir: dir,
    work: work,
    warm: warm
  } do
    File.rm_rf!(Path.dirname(warm))
    env = loop_built(dir)
    {_out, 0} = mix(dir, ["gaterun", "tree1"], env)

    File.write!(Path.join(work, "mix.lock"), "%{dep: 2}\n")
    git(dir, ["-C", work, "commit", "-q", "-am", "lock"])
    git(dir, ["-C", work, "push", "-q", "origin", "HEAD:main"])
    git(dir, ["-C", work, "fetch", "-q", "origin"])
    File.rm_rf!(Path.join(dir, "seeds"))
    {out, 0} = mix(dir, ["gaterun", "tree2"], env)

    assert out =~ "the light run goes to the warm checkout #{warm}", out
    assert File.read!(Path.join(warm, "mix.lock")) == "%{dep: 2}\n"
    assert File.ls!(Path.join(warm, "deps")) == ["fetched"]

    File.write!(Path.join(warm, ".git/lagrange-mix-made"), "")

    {out, 3} =
      mix(
        dir,
        ["test"],
        [
          {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")}
          | List.keydelete(env, "LAGRANGE_MIX_SSH", 0)
        ] ++ [{"STUB_FETCH_S", "30"}]
      )

    assert log(dir) =~ "seat mix test", out
    refute File.dir?(Path.join(warm, "deps")), "the command waited for the fill"
  end

  @tag scenario: "deployment/FR-12240/S3"
  test "a made checkout no run used for 7 days goes, a placed one stays", %{
    tmp_dir: dir,
    warm: warm
  } do
    File.touch!(Path.join(warm, ".git/index"), System.os_time(:second) - 9 * 86_400)

    for {name, days} <- [{"old", 9}, {"used", 1}] do
      other = Path.join(Path.dirname(warm), name)
      git(dir, ["clone", "-q", Path.join(dir, "demo.git"), other])
      made = Path.join(other, ".git/lagrange-mix-made")
      File.write!(made, "")
      File.touch!(made, System.os_time(:second) - days * 86_400)
    end

    {_out, 0} = mix(dir, ["gaterun", "tree1"], loop_built(dir))
    assert Enum.sort(File.ls!(Path.dirname(warm))) == ["demo", "used"]
  end

  # A project whose alias compiles the application before the step, and that ships no rule module of its own.
  defp source_project(dir) do
    work = Path.join(dir, "work")
    host = fn app -> Mix.Project.deps_paths()[app] end

    File.write!(Path.join(work, "mix.exs"), """
    defmodule Demo.MixProject do
      use Mix.Project

      def project do
        [
          app: :demo,
          version: "0.1.0",
          deps: [{:gatehouse, path: #{inspect(host.(:gatehouse))}}],
          deps_path: #{inspect(Mix.Project.deps_path())},
          lockfile: #{inspect(Path.expand(Mix.Project.config()[:lockfile]))},
          aliases: ["gatehouse.step": ["compile", "gatehouse.step"]]
        ]
      end
    end
    """)

    File.write!(
      Path.join(work, ".gatehouse.exs"),
      "[base: \"main\", gates: [preset: :product, precommit: [:source_rules]]]\n"
    )

    File.write!(Path.join(work, ".formatter.exs"), "[inputs: [\"lib/*.ex\"]]\n")
    File.write!(Path.join(work, "lib/a.ex"), "defmodule   Demo do\nend\n")
    libs = Path.join(work, "_build/test/lib")
    File.mkdir_p!(libs)

    for lib <- Path.wildcard(Path.join(Mix.Project.build_path(), "lib/*")),
        Path.basename(lib) not in ~w(demo lagrange_host),
        do: File.ln_s!(lib, Path.join(libs, Path.basename(lib)))

    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "project"])
    work
  end

  defp seats_held(dir) do
    [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/always-busy-ssh")},
      {"LAGRANGE_MIX_MAX_WAIT_S", "0"},
      {"ELIXIR_ERL_OPTIONS", "+S 4"}
    ]
  end

  @tag scenario: "deployment/FR-9364/S1"
  test "a command of the source tree runs beside held seats and compiles nothing", %{tmp_dir: dir} do
    work = source_project(dir)

    env = [
      {"LAGRANGE_MIX_REAL",
       System.find_executable("elixir") |> Path.dirname() |> Path.join("mix")}
    ]

    env = seats_held(dir) ++ env
    test = self()

    compile =
      Task.async(fn ->
        Mix.Project.with_build_lock([deps_build_path: Path.join(work, "_build/test")], fn ->
          send(test, :compiling)
          receive do: (:compiled -> :ok)
        end)
      end)

    assert_receive :compiling, 5_000

    runs =
      for args <- [
            ~w(gatehouse.step source_rules),
            ~w(gatehouse.step readonly,test_integrity --format json),
            ~w(format lib/a.ex)
          ],
          do: {args, Task.async(fn -> mix(dir, args, env) end)}

    for {args, run} <- runs do
      {out, code} = Task.await(run, 100_000)
      assert code == 0, "#{inspect(args)}: #{out}"
      refute out =~ "Compiling", out
      refute out =~ "busy", out
      if "source_rules" in args, do: assert(out =~ "source_rules: passed", out)
    end

    send(compile.pid, :compiled)
    Task.await(compile)
    assert File.read!(Path.join(work, "lib/a.ex")) == "defmodule Demo do\nend\n"
    assert Path.wildcard(Path.join(work, "_build/test/lib/demo/ebin/*")) == []
    refute File.dir?(Path.join(dir, "slots"))
  end

  @tag scenario: "deployment/FR-9364/S2"
  test "a step whose rules the project compiles, or another step, still waits", %{tmp_dir: dir} do
    work = source_project(dir)
    mix = System.find_executable("elixir") |> Path.dirname() |> Path.join("mix")

    File.write!(
      Path.join(work, ".gatehouse.exs"),
      ~s([base: "main", source_rules: [modules: [Demo.Rules]], gates: [preset: :product, precommit: [:source_rules]]]\n)
    )

    env = [{"LAGRANGE_MIX_REAL", mix} | seats_held(dir)]
    {out, 75} = mix(dir, ~w(gatehouse.step source_rules), env)
    assert out =~ "cannot run in place: source_rules needs the project compiled", out
    refute out =~ "Compiling"

    {out, 75} = mix(dir, ~w(gatehouse.step credo), env)
    assert out =~ "cannot run in place: credo needs the project compiled", out
    assert out =~ "waited 0 s for a seat of demo; stopped", out
  end

  defp real_mix,
    do:
      {"LAGRANGE_MIX_REAL",
       System.find_executable("elixir") |> Path.dirname() |> Path.join("mix")}

  # Compiles `source` into the ebin of `app` in the project's test build.
  defp build(work, app, source) do
    lib = Path.join(work, "_build/test/lib/#{app}")
    for dir <- ~w(ebin .mix), do: File.mkdir_p!(Path.join(lib, dir))
    [{module, beam}] = Code.compile_string(source)
    :code.purge(module)
    :code.delete(module)
    File.write!(Path.join(lib, "ebin/#{module}.beam"), beam)
    File.write!(Path.join(lib, ".mix/compile.elixir"), "")
  end

  @tag scenario: "deployment/FR-9364/S3"
  test "an empty copy of the build sends no source command to a seat", %{tmp_dir: dir} do
    work = source_project(dir)

    build(work, "demo", """
    defmodule DemoFormat do
      def features(_opts), do: [extensions: [".ex"]]
      def format(text, _opts), do: text <> "# formatted\\n"
    end
    """)

    File.write!(
      Path.join(work, ".formatter.exs"),
      "[inputs: [\"lib/*.ex\"], plugins: [DemoFormat]]\n"
    )

    copy = Path.join(work, "_build/as-me")
    File.mkdir_p!(Path.join(copy, "dev/lib/demo/.mix"))
    env = [{"MIX_BUILD_ROOT", copy}, real_mix() | seats_held(dir)]

    for args <- [~w(format lib/a.ex), ~w(gatehouse.step source_rules)] do
      {out, code} = mix(dir, args, env)
      assert code == 0, "#{inspect(args)}: #{out}"
      refute out =~ "busy", out
    end

    assert File.read!(Path.join(work, "lib/a.ex")) =~ "# formatted"
  end

  @tag scenario: "deployment/FR-9364/S4"
  test "rule modules built from the sources as they are run in place, edited ones wait", %{
    tmp_dir: dir
  } do
    work = source_project(dir)
    source = Path.join(work, "rules/lib/rules.ex")
    File.mkdir_p!(Path.dirname(source))
    File.write!(source, "defmodule DemoRules do\n  def rules, do: []\nend\n")
    File.touch!(source, System.os_time(:second) - 60)
    build(work, "rules", File.read!(source))

    File.write!(Path.join(work, "rules/mix.exs"), """
    defmodule Rules.MixProject do
      use Mix.Project
      def project, do: [app: :rules, version: "0.1.0"]
    end
    """)

    mix_exs = Path.join(work, "mix.exs")
    text = File.read!(mix_exs)
    File.write!(mix_exs, String.replace(text, "deps: [", "deps: [{:rules, path: \"rules\"}, "))

    File.write!(
      Path.join(work, ".gatehouse.exs"),
      ~s([base: "main", source_rules: [modules: [DemoRules]], gates: [preset: :product, precommit: [:source_rules]]]\n)
    )

    env = [real_mix() | seats_held(dir)]
    {out, code} = mix(dir, ~w(gatehouse.step source_rules), env)
    assert code == 0, out
    refute out =~ "busy", out

    File.touch!(source, System.os_time(:second) + 60)
    {out, 75} = mix(dir, ~w(gatehouse.step source_rules), env)
    assert out =~ "cannot run in place: source_rules needs the project compiled", out
  end

  @tag scenario: "deployment/FR-9364/S1"
  test "the task runs by module on the caller's build, its exit the command's", %{
    tmp_dir: dir,
    work: work
  } do
    {_out, 75} = mix(dir, ~w(gatehouse.openspec.task c 1.1), seats_held(dir))
    refute log(dir) =~ "warm mix"

    beam = "lib/gatehouse_openspec/ebin/Elixir.Mix.Tasks.Gatehouse.Openspec.Task.beam"
    built = Path.join([dir, "root/dev", beam])
    File.mkdir_p!(Path.dirname(built))
    File.write!(built, "")

    env = [{"MIX_BUILD_ROOT", Path.join(dir, "root")} | seats_held(dir)]
    {out, 4} = mix(dir, ~w(gatehouse.openspec.task c 1.1), env)
    refute out =~ "busy", out

    assert log(dir) =~
             ~r/Gatehouse\.Openspec\.Task c 1\.1 in #{Path.basename(work)} nice 19 run local only 1/
  end

  @tag scenario: "deployment/FR-9364/S1"
  test "a set MIX_ENV takes the tree's build of it before another env of the caller's", %{
    tmp_dir: dir,
    work: work
  } do
    for build <- [Path.join(dir, "root/dev"), Path.join(work, "_build/test")] do
      beam = Path.join(build, "lib/gatehouse/ebin/Elixir.Mix.Tasks.Gatehouse.Step.beam")
      File.mkdir_p!(Path.dirname(beam))
      File.write!(beam, "")
    end

    real = Path.join(dir, "bin/env-mix")

    File.write!(real, """
    #!/bin/sh
    while [ "$1" != -- ]; do shift; done
    : > "$2"
    echo "ran in $MIX_ENV"
    """)

    File.chmod!(real, 0o755)
    env = [{"LAGRANGE_MIX_REAL", real}, {"MIX_BUILD_ROOT", Path.join(dir, "root")}]
    step = ~w(gatehouse.step readonly,test_integrity)

    {out, 0} = mix(dir, step, [{"MIX_ENV", "test"} | env] ++ seats_held(dir))
    assert out =~ "ran in test", out
    {out, 0} = mix(dir, step, [{"MIX_ENV", nil} | env] ++ seats_held(dir))
    assert out =~ "ran in dev", out
  end

  @tag scenario: "deployment/FR-9364/S1"
  test "the checks of a push run on the caller's build, no seat asked", %{
    tmp_dir: dir,
    work: work
  } do
    for beam <- ~w(gatehouse/ebin/Elixir.Mix.Tasks.Gatehouse.Passed.beam
                   gatehouse_openspec/ebin/Elixir.Mix.Tasks.Gatehouse.Openspec.TreeCheck.beam) do
      built = Path.join([dir, "root/dev/lib", beam])
      File.mkdir_p!(Path.dirname(built))
      File.write!(built, "")
    end

    env = [{"MIX_BUILD_ROOT", Path.join(dir, "root")} | seats_held(dir)]
    here = "in #{Path.basename(work)} nice 19 run local only 1"

    for {args, ran} <- [
          {~w(gatehouse.passed precommit abc), "Gatehouse.Passed precommit abc"},
          {~w(gatehouse.passed prepush abc), "Gatehouse.Passed prepush abc"},
          {~w(gatehouse.openspec.tree_check abc), "Gatehouse.Openspec.TreeCheck abc"}
        ] do
      {out, code} = mix(dir, args, env)
      assert code == 4, out
      refute out =~ "busy", out
      assert log(dir) =~ "#{ran} #{here}"
    end

    {out, 75} = mix(dir, ~w(gatehouse.passed openspec.check abc), env)
    assert out =~ "busy", out
    refute log(dir) =~ "Gatehouse.Passed openspec.check"
  end

  @tag scenario: ["deployment/FR-12273/S1", "deployment/FR-12273/S2"]
  test "the gate export and a commit without code run here, a commit with code asks a seat", %{
    tmp_dir: dir,
    work: work
  } do
    for task <- ~w(GateExport TaskCommit) do
      beam =
        "root/dev/lib/gatehouse_openspec/ebin/Elixir.Mix.Tasks.Gatehouse.Openspec.#{task}.beam"

      File.mkdir_p!(Path.dirname(Path.join(dir, beam)))
      File.write!(Path.join(dir, beam), "")
    end

    env = [{"MIX_BUILD_ROOT", Path.join(dir, "root")} | seats_held(dir)]
    here = "in #{Path.basename(work)} nice 19 run local only 1"

    {out, 4} = mix(dir, ~w(gatehouse.openspec.gate_export), env)
    refute out =~ "busy", out
    assert log(dir) =~ "Gatehouse.Openspec.GateExport #{here}"

    change = Path.join(work, "openspec/changes/c")
    File.mkdir_p!(change)
    File.write!(Path.join(change, "tasks.md"), "- [x] 1.1 A\n")
    File.write!(Path.join(change, ".openspec.yaml"), "status: draft\n")
    git(dir, ["-C", work, "add", "openspec"])
    {out, 4} = mix(dir, ~w(gatehouse.openspec.task_commit c 1.1), env)
    refute out =~ "busy", out
    assert log(dir) =~ "Gatehouse.Openspec.TaskCommit c 1.1 #{here}"

    File.write!(Path.join(dir, "stub.log"), "")
    git(dir, ["-C", work, "add", "lib/b.ex"])
    {out, 75} = mix(dir, ~w(gatehouse.openspec.task_commit c 1.1), env)
    assert out =~ "busy", out
    refute log(dir) =~ "TaskCommit"
  end

  @tag requirement: "coding-loop/FR-684"
  test "the seat registration runs on this host's build, never on a seat", %{
    tmp_dir: dir,
    work: work
  } do
    beam = "lib/gatehouse/ebin/Elixir.Mix.Tasks.Gatehouse.Seat.Install.beam"
    built = Path.join([dir, "root/dev", beam])
    File.mkdir_p!(Path.dirname(built))
    File.write!(built, "")

    env = [{"MIX_BUILD_ROOT", Path.join(dir, "root")} | seats_held(dir)]
    {out, 4} = mix(dir, ~w(gatehouse.seat.install), env)
    refute out =~ "busy", out

    assert log(dir) =~
             ~r/Gatehouse\.Seat\.Install in #{Path.basename(work)} nice 19 run local only 1/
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
