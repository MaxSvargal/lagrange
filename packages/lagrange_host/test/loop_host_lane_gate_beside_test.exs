# protects: deployment/FR-12315, a landing that waits for memory keeps its place and the memory it needs, a lane run that
# fits beside that need starts, and such runs hold the landing back for a measured time at most
# protects: deployment/FR-12307, a run the kernel ended for memory ends with no verdict and names the limit
defmodule LagrangeHost.LoopHostLaneGateBesideTest do
  use ExUnit.Case, async: true

  @moduletag :flock
  @moduletag :linux_host
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @gate Path.join(
          LagrangeHost.priv(),
          "ansible/roles/loop_host/files/lagrange-lane-gate"
        )

  @small "precommit-step:format"
  @large "precommit-step:credo"
  @yields "a landing check waits for the next free seat and goes first"
  @for_memory "MemAvailable 30000 MB less 10000 MB still due to admitted runs leaves 20000 MB, under the peak " <>
                "20000 MB of demo precommit plus the reserve 4096 MB; the host is busy"

  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    echo "ran $1" >> "$STUB_LOG"
    if [ -n "$STUB_KILLS" ]; then
      g="$LAGRANGE_LANE_GATE_CGROUP_ROOT$(sed -n 's/^0:://p' /proc/self/cgroup)"
      mkdir -p "$g" && echo "oom_kill $STUB_KILLS" > "$g/memory.events"
    fi
    [ "${STUB_EXIT:-0}" = 0 ] || echo "red: format failed after 1 s"
    exit "${STUB_EXIT:-0}"
    """,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "systemd-run" => ~S"""
    #!/bin/bash
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
      esac
      shift
    done
    [ -n "$STUB_RESULT" ] || exec "$@"
    echo "red: format failed after 1 s"
    echo "Finished with result: $STUB_RESULT" >&2
    exit 1
    """,
    "as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    exec "$@"
    """
  }

  # A landing counts at 20000 MB, the small lane run at 2000 and the large one at 6000; every run took 600 s. Of 30000 MB
  # free, a run admitted before the landing came is still due 10000.
  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    for repo <- ~w(demo other), do: conf(dir, repo, 3)
    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    meminfo(dir, 30_000)
    rows(dir, 4)
    now = System.os_time(:second)
    admitted(dir, 10_000, now - 900)
    %{now: now, pid: live()}
  end

  defp conf(dir, repo, seats) do
    File.write!(Path.join(dir, "#{repo}.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(dir, "bin/as")}
    LANE_GATE_SEATS=#{seats}
    LANE_GATE_POLL_S=1
    LANE_GATE_COST_PER_CPU=0
    """)
  end

  defp meminfo(dir, mb),
    do: File.write!(Path.join(dir, "meminfo"), "MemAvailable:   #{mb * 1024} kB\n")

  defp rows(dir, each) do
    File.mkdir_p!(Path.join(dir, "logs"))

    rows =
      for repo <- ~w(demo other),
          {gate, mb} <- [{"precommit", 20_000}, {@small, 2000}, {@large, 6000}],
          _ <- 1..each,
          do: "1764900000\t#{repo}\t#{gate}\tt\t0\t#{mb}\t#{mb}\t10\t600\t0\t0\tk\n"

    File.write!(Path.join(dir, "logs/runs.tsv"), rows)
  end

  defp live do
    port = Port.open({:spawn_executable, System.find_executable("sleep")}, args: ["300"])
    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}"], stderr_to_stdout: true) end)
    pid
  end

  # A live run counted at `mb`, none of it taken yet, admitted at `at`.
  defp admitted(dir, mb, at) do
    pid = live()
    path = Path.join(dir, "logs/lane-gate-demo-cost/admitted/#{pid}")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "precommit 1 #{pid} #{mb} unit-#{pid}\n")
    File.touch!(path, at)
  end

  defp landing(dir, pid, since, why, repo \\ "demo") do
    path = Path.join(dir, "logs/lane-gate-#{repo}-land-wait/#{pid}")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "precommit abc #{since} land\n#{why}\n")
  end

  defp held(dir, seat, pid) do
    lock = Path.join(dir, "logs/lane-gate-demo-#{seat}.lock")
    File.mkdir_p!(Path.join(lock, "clients"))
    File.write!(Path.join(lock, "pid"), "#{pid}\n")
    File.write!(Path.join(lock, "gate"), "precommit\n")
  end

  defp env(dir) do
    unset =
      for name <- ~w(LAGRANGE_MIX_RUN LANE_GATE_EXIT LANE_GATE_RUN MIX_DEPS_PATH MIX_BUILD_PATH
                     MIX_BUILD_ROOT GATEHOUSE_LOCAL_ONLY MIX_ENV CLAUDECODE),
          do: {name, nil}

    unset ++
      [
        {"GIT_AUTHOR_NAME", "t"},
        {"GIT_AUTHOR_EMAIL", "t@localhost"},
        {"GIT_COMMITTER_NAME", "t"},
        {"GIT_COMMITTER_EMAIL", "t@localhost"},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"STUB_LOG", Path.join(dir, "stub.log")},
        {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
        {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
        {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "none")}
      ]
  end

  defp gate(dir, args, repo \\ "demo") do
    {out, _} =
      System.cmd("bash", [@gate, repo | args],
        env: [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "#{repo}.env")} | env(dir)],
        stderr_to_stdout: true
      )

    out
  end

  defp claim(dir, run, repo \\ "demo"), do: gate(dir, ["admission", run], repo)

  @tag scenario: "deployment/FR-12315/S1"
  test "a lane run that fits beside the need of the landing starts, a larger one yields", ctx do
    landing(ctx.tmp_dir, ctx.pid, ctx.now, @for_memory)

    assert claim(ctx.tmp_dir, @small) =~ "admit " <> @small
    assert claim(ctx.tmp_dir, @large) =~ @yields
    assert claim(ctx.tmp_dir, @small, "other") =~ "admit " <> @small

    assert claim(ctx.tmp_dir, @large, "other") =~
             "a landing of demo waits for the host and goes first"
  end

  @tag scenario: "deployment/FR-12315/S2"
  test "lane runs started beside the landing never add up to its memory", ctx do
    landing(ctx.tmp_dir, ctx.pid, ctx.now - 60, @for_memory)

    admitted(ctx.tmp_dir, 2000, ctx.now)
    assert claim(ctx.tmp_dir, @small) =~ "admit " <> @small
    admitted(ctx.tmp_dir, 2000, ctx.now)
    assert claim(ctx.tmp_dir, @small) =~ @yields
  end

  @tag scenario: "deployment/FR-12315/S3"
  test "after the measured time of a run, and with too few measured, every lane run yields",
       ctx do
    landing(ctx.tmp_dir, ctx.pid, ctx.now - 500, @for_memory)
    assert claim(ctx.tmp_dir, @small) =~ "admit " <> @small
    landing(ctx.tmp_dir, ctx.pid, ctx.now - 600, @for_memory)
    assert claim(ctx.tmp_dir, @small) =~ @yields

    landing(ctx.tmp_dir, ctx.pid, ctx.now, @for_memory)
    rows(ctx.tmp_dir, 1)
    assert claim(ctx.tmp_dir, @small) =~ @yields
  end

  @tag scenario: "deployment/FR-12315/S4"
  test "one free seat stays for the landing", ctx do
    landing(ctx.tmp_dir, ctx.pid, ctx.now, @for_memory)
    held(ctx.tmp_dir, 1, ctx.pid)
    assert claim(ctx.tmp_dir, @small) =~ "admit " <> @small
    held(ctx.tmp_dir, 2, ctx.pid)
    assert claim(ctx.tmp_dir, @small) =~ @yields
  end

  @tag scenario: "deployment/FR-12315/S5"
  test "a landing that waits for anything but memory holds every lane run", ctx do
    for why <- [
          "cpu pressure 30.00 at or over the bound 20 (some avg60); the host is busy",
          "all 3 lane-gate seats of demo are busy: x",
          ""
        ] do
      landing(ctx.tmp_dir, ctx.pid, ctx.now, why)
      assert claim(ctx.tmp_dir, @small) =~ @yields
    end
  end

  @tag scenario: "deployment/FR-12315/S6"
  test "a small check runs while a real landing waits, then the landing runs", %{tmp_dir: dir} do
    bundle = bundle(dir)

    for ticket <- [[], ["--ticket=t1"]] do
      meminfo(dir, 30_000)

      landing =
        Task.async(fn -> run(dir, bundle, ~w(precommit --class=land --wait) ++ ticket) end)

      LagrangeTestKit.Within.until(
        fn ->
          dir
          |> Path.join("logs/lane-gate-demo-land-wait/*")
          |> Path.wildcard()
          |> Enum.any?(&(File.read(&1) |> elem(1) |> to_string() =~ "the host is busy"))
        end,
        timeout: 60_000,
        label: "a landing that waits for memory"
      )

      assert {out, 0} = run(dir, bundle, [@small])
      assert out =~ "lane-gate: seat ", out
      assert Task.yield(landing, 0) == nil

      meminfo(dir, 60_000)
      assert {out, 0} = Task.await(landing, 60_000)
      assert out =~ "this landing check waits for the host", out
      File.rm_rf!(Path.join(dir, "logs/lane-gate-demo-green"))
    end
  end

  @tag scenario: "deployment/FR-12307/S3"
  test "a run the kernel ended for memory has no verdict, any other end keeps its exit", ctx do
    dir = ctx.tmp_dir
    bundle = bundle(dir)
    meminfo(dir, 60_000)

    ended =
      ~r/^lane-gate: seat \d of demo ended for memory, peak (-|\d+) MB, limit the memory of the host; no verdict, run it again$/m

    for {env, exit, memory?} <- [
          {[{"STUB_RESULT", "oom-kill"}], 75, true},
          {[{"STUB_RESULT", "timeout"}], 1, false},
          {[{"STUB_KILLS", "1"}, {"STUB_EXIT", "1"}], 75, true},
          {[{"STUB_KILLS", "0"}, {"STUB_EXIT", "1"}], 1, false},
          {[{"STUB_KILLS", "1"}], 0, false}
        ] do
      assert {out, ^exit} = run(dir, bundle, [@small], env)
      assert out =~ ended == memory?, out
      assert out =~ "lane-gate: red step" == (exit == 1), out
    end
  end

  defp run(dir, bundle, args, extra \\ []) do
    System.cmd(
      "sh",
      ["-c", ~S|f="$1"; shift; exec bash "$0" demo "$@" < "$f"|, @gate, bundle | args],
      env: [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "demo.env")} | env(dir)] ++ extra,
      stderr_to_stdout: true
    )
  end

  defp bundle(dir) do
    work = Path.join(dir, "work")
    File.mkdir_p!(work)
    File.write!(Path.join(work, "mix.exs"), "x\n")
    File.write!(Path.join(work, ".gitignore"), "_build/\ndeps/\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(work, ["add", "-A"])
    git(work, ["commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, "demo.git"])
    git(dir, ["clone", "-q", "demo.git", "clone"])
    File.mkdir_p!(Path.join(dir, "clone/deps"))
    File.write!(Path.join(work, "a.txt"), "x\n")
    git(work, ["add", "-A"])
    git(work, ["commit", "-q", "-m", "two"])
    path = Path.join(dir, "tree.bundle")
    git(work, ["bundle", "create", "-q", path, "HEAD~1..main"])
    path
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: env(dir), stderr_to_stdout: true)
    String.trim(out)
  end
end
