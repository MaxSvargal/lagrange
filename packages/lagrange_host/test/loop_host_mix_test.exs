# protects: coding-loop/FR-1919 no mix command builds or tests on the loop host; deployment/FR-1676 the mix
# of a loop host runs each command on a lane-gate seat of the check host and brings back its output, its exit and
# only the files, index and commit it changed, waits for a busy seat, runs the loop's own VM here on the seat's
# build and falls back here with build:fallback:130 when the check host does not answer, its local runs set
# GATEHOUSE_LOCAL_ONLY=1 so no route places them twice (testing/FR-1616); deployment/FR-1677 the
# entry runs a mix gate in a seat and sends its result on stdout; testing/FR-1609/S3 the verdict a hook gate
# recorded on the seat reaches the record of the checkout; testing/FR-1833/S3 the seat run's ignored record of
# reds comes back
defmodule LagrangeHost.LoopHostMixTest do
  use ExUnit.Case, async: true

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

  # The seat's mix: `format` rewrites lib/a.ex, `commitit` commits, `compile` writes a beam; every other command
  # exits 3. The local mix (the toolchain's) records how it ran.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    [ "$1" = deps.get ] && { echo "Resolving Hex dependencies"; exit 0; }
    echo "seat mix $* in ${PWD##*/} env ${MIX_ENV:-none} deps ${MIX_DEPS_PATH:-none}" >> "$STUB_LOG"
    [ -e _build/dev/keep ] && echo "seat has the sender's _build" >> "$STUB_LOG"
    echo "Compiling 3 files (.ex)"
    case "$1" in
      fmtin) echo "stdin: $(cat)"; exit 0 ;;
      gaterun) r="$(git rev-parse --path-format=absolute --git-common-dir)/gatehouse"; mkdir -p "$r"
        printf '{"gate":"precommit","status":"passed","tree":"%s"}\n' "$(git write-tree)" >> "$r/verdicts.jsonl"; exit 0 ;;
      format) printf 'formatted\n' > lib/a.ex; exit 3 ;;
      commitit) git add -A && git commit -q -m "made on the seat"; exit 0 ;;
      reds) n=$(($(cat "$STUB_LOG.reds" 2>/dev/null || echo 0) + 1)); echo "$n" > "$STUB_LOG.reds"
        mkdir -p .gatehouse && printf '/reds.jsonl\n/.gitignore\n' > .gatehouse/.gitignore
        printf '{"step":"run%s"}\n' "$n" > .gatehouse/reds.jsonl; exit 1 ;;
      compile) mkdir -p "_build/${MIX_ENV:-dev}/lib/app/ebin" deps/dep/include && echo beam > "_build/${MIX_ENV:-dev}/lib/app/ebin/a.beam"
        echo hrl > deps/dep/include/h.hrl && mkdir -p "_build/${MIX_ENV:-dev}/lib/dep" &&
        ln -s ../../../../deps/dep/include "_build/${MIX_ENV:-dev}/lib/dep/include"; exit 0 ;;
    esac
    exit 3
    """,
    "local-mix" => ~S"""
    #!/bin/sh
    echo "local mix $* run ${LAGRANGE_MIX_RUN%%:*} build ${MIX_BUILD_PATH:-none} only ${GATEHOUSE_LOCAL_ONLY:-none}" >> "$STUB_LOG"
    if [ -n "${MIX_BUILD_PATH:-}" ]; then
      if flock -n -x "${MIX_BUILD_PATH%/_build/*}/.done" true; then echo "build unheld"; else echo "build held"; fi >> "$STUB_LOG"
    fi
    exit 0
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
    echo "ssh $1" >> "$STUB_LOG"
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
    "dead-once-ssh" => ~S"""
    #!/bin/bash
    if [ ! -e "$STUB_LOG.dead" ]; then
      : > "$STUB_LOG.dead"
      echo "ssh: connect to host seat port 22: Connection refused" >&2
      exit 255
    fi
    exec ssh "$@"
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
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "load-high"), "999.00 999.00 999.00 1/100 1234\n")
    File.write!(Path.join(dir, "load-low"), "0.00 0.00 0.00 1/100 1234\n")
    File.write!(Path.join(dir, "stub.log"), "")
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
          {"LAGRANGE_MIX_CONF", Path.join(dir, "none.env")},
          {"LAGRANGE_MIX_HOST", "gate@seat"},
          {"LAGRANGE_MIX_REAL", Path.join(bin, "local-mix")},
          {"LAGRANGE_MIX_CACHE", Path.join(dir, "cache")},
          {"LAGRANGE_MIX_POLL_S", "1"},
          {"LAGRANGE_MIX_LOADAVG", Path.join(dir, "load-high")},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil},
          {"MIX_ENV", nil}
        ],
      &List.keymember?(env, elem(&1, 0), 0)
    ) ++ env
  end

  defp log(dir), do: File.read!(Path.join(dir, "stub.log"))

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

  @tag scenario: "deployment/FR-1676/S1"
  test "a command that commits on the seat moves HEAD here to its commit", %{
    tmp_dir: dir,
    work: work
  } do
    head = git(dir, ["-C", work, "rev-parse", "HEAD"])
    {out, 0} = mix(dir, ["commitit"])

    assert git(dir, ["-C", work, "log", "-1", "--format=%s %an"]) == "made on the seat t", out
    assert git(dir, ["-C", work, "rev-parse", "HEAD^"]) == head
    assert git(dir, ["-C", work, "status", "--short"]) == ""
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

  @tag scenario: "coding-loop/FR-1919/S3"
  test "every seat busy and this host at its cores: the run waits and takes the first free seat",
       %{
         tmp_dir: dir
       } do
    {out, 3} = mix(dir, ["test"], [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")}])

    assert [_] = Regex.scan(~r/this run waits for the first free seat/, out)
    refute out =~ "build:fallback:130"

    assert log(dir) =~ "seat mix test in clone"
    refute log(dir) =~ "local mix"
  end

  @tag scenario: "coding-loop/FR-1919/S2"
  test "every seat busy and this host under its cores: the run overflows here, niced, with the alert",
       %{
         tmp_dir: dir
       } do
    {out, 0} =
      mix(dir, ["test"], [
        {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/busy-ssh")},
        {"LAGRANGE_MIX_LOADAVG", Path.join(dir, "load-low")}
      ])

    assert [_] = Regex.scan(~r/build:fallback:130 every seat of demo on gate@seat is busy/, out)
    assert log(dir) =~ "local mix test run fallback build none only 1\n"
    refute log(dir) =~ "seat mix"
  end

  @tag scenario: "deployment/FR-1676/S2"
  test "a check host that does not answer counts as busy: at its cores this host waits, then the seat runs it",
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
        {"LAGRANGE_MIX_LOADAVG", Path.join(dir, "load-low")}
      ])

    assert [_] = Regex.scan(~r/build:fallback:130/, out)

    assert log(dir) =~
             "local mix deps.get run fallback build none only 1\nlocal mix test run fallback"

    assert log(dir) =~ "local mix test run fallback build none only 1\n"

    assert File.read!(Path.join(dir, "state/lagrange/build-fallback.log")) =~
             ~r/Z .*work the check host gate@seat does not answer/
  end

  test "a fallback fetches the deps here once per mix.lock", %{tmp_dir: dir, work: work} do
    env = [
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/dead-ssh")},
      {"LAGRANGE_MIX_LOADAVG", Path.join(dir, "load-low")}
    ]

    {_, 0} = mix(dir, ["test"], env)
    {_, 0} = mix(dir, ["test"], env)
    assert [_] = Regex.scan(~r/local mix deps.get/, log(dir))

    File.write!(Path.join(work, "mix.lock"), "%{\"dep\": 2}\n")
    {_, 0} = mix(dir, ["test"], env)
    assert [_, _] = Regex.scan(~r/local mix deps.get/, log(dir))
  end

  @tag scenario: "deployment/FR-1676/S4"
  test "the loop VM runs here on a build the seat made for its tree, fetched once", %{
    tmp_dir: dir
  } do
    {out, 0} = mix(dir, ["lagrange.loop", "status"])
    assert log(dir) =~ "seat mix compile in clone env none deps none\n", out
    assert [build] = Path.wildcard(Path.join(dir, "cache/demo/build-*-dev"))
    assert File.read!(Path.join(build, "_build/dev/lib/app/ebin/a.beam")) == "beam\n"
    assert File.read!(Path.join(build, "_build/dev/lib/dep/include/h.hrl")) == "hrl\n"

    assert log(dir) =~
             "local mix lagrange.loop status run local-vm build #{build}/_build/dev only 1\n"

    File.write!(Path.join(dir, "stub.log"), "")
    {_, 0} = mix(dir, ["lagrange.loop", "status"])
    refute log(dir) =~ "seat mix"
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

    {out, 0} = mix(dir, ["lagrange.loop", "status"])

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
              "lagrange_loop_check_hosts" => [
                %{"host" => "gate@178.0.0.1", "repos" => ["lagrange"]}
              ]
            })
          ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert File.read!(dest) =~ "LAGRANGE_MIX_HOST=gate@178.0.0.1\n", out
    assert File.read!(dest) =~ "LAGRANGE_MIX_REPOS=\"lagrange\"\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_KEY=/etc/lagrange/check-host.key\n"
    assert File.read!(dest) =~ "LAGRANGE_MIX_REAL=/usr/local/bin/mix\n"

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
        fleet_vars
      )

    assert env =~ "LAGRANGE_MIX_HOST=gate@178.0.0.1\n"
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
    assert [_] = Regex.scan(~r/the seat lacks the base [0-9a-f]+; the run sends its bundle over/, out)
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

    {_, 0} = System.cmd("kill", ["-TERM", String.trim(File.read!(pidfile))])
    {out, status} = Task.await(run, 10_000)

    assert status == 143, out
    assert File.ls!(tmp) == []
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
