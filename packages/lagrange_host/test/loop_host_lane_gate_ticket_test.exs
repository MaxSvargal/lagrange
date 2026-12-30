# protects: deployment/FR-12262, an attached run of `lagrange-mix` that finds no seat keeps its place in the seat queue
# between its polls, so no run of its class that came later goes first; a run that is gone holds nobody back
# protects: deployment/FR-12271, `queue` names the holder of each seat and, for each waiting run, how long it waits and
# what refused it, for an account with no settings of its own, and it changes nothing
# protects: deployment/FR-12308, a landing with several check hosts starts on the first with room, and holds the lane checks
# back on each while it waits
defmodule LagrangeHost.LoopHostLaneGateTicketTest do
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

  # `systemd-run` without --wait starts its command in the background, detached from the caller.
  @bins %{
    "mix" => ~S"""
    #!/bin/sh
    case "$1" in precommit | attached) echo "ran $1 $(cat lib/a.ex)" >> "$STUB_LOG" ;; esac
    exit 0
    """,
    "local-mix" => "#!/bin/sh\nexit 0\n",
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "systemd-run" => ~S"""
    #!/bin/bash
    wait=""
    while [ "${1#--}" != "$1" ]; do
      case "$1" in
        --working-directory=*) cd "${1#--working-directory=}" ;;
        --setenv=*) export "${1#--setenv=}" ;;
        --wait | --scope) wait=1 ;;
      esac
      shift
    done
    [ -n "$wait" ] && exec "$@"
    "$@" < /dev/null > /dev/null 2>&1 &
    """,
    "as" => ~S"""
    #!/bin/sh
    while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
    exec "$@"
    """,
    "ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    shift 2
    exec env -u MIX_BUILD_ROOT bash "$LANE_GATE" "$@"
    """,
    "two-ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    [ "$1" != gate@second ] || export LAGRANGE_LANE_GATE_CONF="$SECOND_CONF" LAGRANGE_LANE_GATE_LOADAVG="$SECOND_LOAD"
    exec ssh "$@"
    """,
    "old-ssh" => ~S"""
    #!/bin/bash
    case "$*" in *--ticket*)
      echo "lagrange-lane-gate: usage: lagrange-lane-gate REPO" >&2
      exit 2 ;;
    esac
    exec ssh "$@"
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
    File.write!(Path.join(work, "lib/a.ex"), "main\n")
    File.write!(Path.join(work, "mix.exs"), "x\n")
    File.write!(Path.join(work, ".gitignore"), "_build/\ndeps/\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(work, ["add", "-A"])
    git(work, ["commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, "demo.git"])
    git(dir, ["clone", "-q", "demo.git", "clone"])
    git(work, ["remote", "add", "origin", Path.join(dir, "demo.git")])
    git(work, ["fetch", "-q", "origin"])
    File.mkdir_p!(Path.join(dir, "clone/deps"))

    File.write!(Path.join(dir, "gate.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_AS=#{Path.join(bin, "as")}
    LANE_GATE_SEATS=1
    LANE_GATE_POLL_S=1
    """)

    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "stat0"), "cpu  0 0 0 0 0 0 0 0 0 0\n")
    File.write!(Path.join(dir, "stat80"), "cpu  51 4 10 14 6 5 5 5 0 0\n")
    File.write!(Path.join(dir, "stub.log"), "")
    %{holder: hold(dir)}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    String.trim(out)
  end

  # The one seat, held by a live process until `release/1`.
  defp hold(dir) do
    port = Port.open({:spawn_executable, System.find_executable("sleep")}, args: ["300"])
    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> release(pid) end)
    lock = Path.join(dir, "logs/lane-gate-demo-1.lock")
    File.mkdir_p!(Path.join(lock, "clients"))
    File.write!(Path.join(lock, "pid"), "#{pid}\n")
    File.write!(Path.join(lock, "gate"), "precommit\n")
    File.write!(Path.join(lock, "holder"), "tree hhh from elsewhere\n")
    pid
  end

  defp release(pid),
    do: System.cmd("kill", ["-9", Integer.to_string(pid)], stderr_to_stdout: true)

  defp env(dir, extra) do
    bin = Path.join(dir, "bin")

    unset =
      for name <-
            ~w(LAGRANGE_MIX_RUN LANE_GATE_EXIT LANE_GATE_RUN MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT GATEHOUSE_LOCAL_ONLY MIX_ENV CLAUDECODE),
          do: {name, nil}

    @git_env ++
      unset ++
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
        {"LAGRANGE_MIX_POLL_S", "3"},
        {"LAGRANGE_MIX_CPU_CEIL_PCT", "0"},
        {"LAGRANGE_MIX_STAT", Path.join(dir, "stat0") <> ":" <> Path.join(dir, "stat80")},
        {"LAGRANGE_MIX_SLOT_DIR", Path.join(dir, "slots")}
      ] ++ extra
  end

  # Starts the shim's `mix attached`, which finds the seat held and waits; returns its port and pid.
  defp attached(dir, extra \\ []) do
    port =
      Port.open({:spawn_executable, System.find_executable("bash")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: [@shim, "attached"],
        cd: Path.join(dir, "work"),
        env:
          for(
            {k, v} <- env(dir, extra),
            do: {to_charlist(k), if(v, do: to_charlist(v), else: false)}
          )
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", [Integer.to_string(pid)], stderr_to_stdout: true) end)
    {port, pid}
  end

  # A detached precommit of a tree of its own; returns what the entry printed.
  defp detached(dir, n) do
    work = Path.join(dir, "lane-#{n}")
    git(dir, ["clone", "-q", "demo.git", work])
    File.write!(Path.join(work, "lib/a.ex"), "#{n}\n")
    git(work, ["commit", "-q", "-am", "lane #{n}"])
    bundle = Path.join(dir, "#{n}.bundle")
    git(work, ["bundle", "create", "-q", bundle, "origin/main..main"])

    {out, 0} =
      System.cmd("sh", ["-c", ~S|exec bash "$0" demo precommit --detach < "$1"|, @gate, bundle],
        env: env(dir, []),
        stderr_to_stdout: true
      )

    out
  end

  defp queue(dir) do
    case File.ls(Path.join(dir, "logs/lane-gate-demo-queue")) do
      {:ok, names} -> names
      _ -> []
    end
  end

  defp ran(dir),
    do: dir |> Path.join("stub.log") |> File.read!() |> String.split("\n", trim: true)

  # Returns once the run printed `text`: it is between two polls then, with no gate entry of its own.
  defp said(port, text, out \\ "") do
    assert_receive {^port, {:data, more}}, 30_000
    unless String.contains?(out <> more, text), do: said(port, text, out <> more)
  end

  defp eventually(fun, tenths \\ 600) do
    cond do
      value = fun.() ->
        value

      tenths == 0 ->
        flunk("never happened")

      true ->
        Process.sleep(100)
        eventually(fun, tenths - 1)
    end
  end

  # Six gates in a row: under a full host one of them took 18 s on 2026-12-29.
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-12262/S1"
  test "an attached run that waits goes before five detached runs that came later", %{
    tmp_dir: dir,
    holder: holder
  } do
    {port, _} = attached(dir)
    eventually(fn -> match?([_], queue(dir)) end)

    for n <- 1..5, do: assert(detached(dir, n) =~ ~r/ of demo queued #{n + 1}$/m)
    assert ran(dir) == []
    release(holder)

    assert_receive {^port, {:exit_status, 0}}, 60_000
    eventually(fn -> length(ran(dir)) == 6 end, 1800)
    assert ["ran attached main" | rest] = ran(dir)
    assert Enum.sort(rest) == for(n <- 1..5, do: "ran precommit #{n}")
    eventually(fn -> queue(dir) == [] end)
  end

  @tag scenario: "deployment/FR-12262/S2"
  test "a run that is stopped leaves the queue, and one killed outright holds nobody back", %{
    tmp_dir: dir,
    holder: holder
  } do
    {port, pid} = attached(dir)
    said(port, "waits for the first free seat")
    assert [_] = queue(dir)
    System.cmd("kill", ["-TERM", Integer.to_string(pid)])
    assert_receive {^port, {:exit_status, 143}}, 20_000
    assert queue(dir) == []

    File.write!(Path.join(dir, "gate.env"), "LANE_GATE_TICKET_S=4\n", [:append])
    {_port, pid} = attached(dir)
    eventually(fn -> match?([_], queue(dir)) end)
    System.cmd("kill", ["-KILL", Integer.to_string(pid)])
    detached(dir, 1)
    release(holder)
    eventually(fn -> ran(dir) == ["ran precommit 1"] end)
  end

  defp seat_queue(dir, args \\ [], extra \\ []) do
    System.cmd("bash", [@gate, "demo", "queue" | args],
      env: env(dir, extra),
      stderr_to_stdout: true
    )
  end

  defp seat_json(dir, extra \\ []) do
    {out, 0} = seat_queue(dir, ["--json"], extra)
    JSON.decode!(out)
  end

  defp entry(dir, name, lines) do
    queue = Path.join(dir, "logs/lane-gate-demo-queue")
    File.mkdir_p!(queue)
    File.write!(Path.join(queue, name), Enum.map(lines, &[&1, "\n"]))
  end

  @tag scenario: "deployment/FR-12271/S1"
  test "the seat queue names the holder and why each waiting run was refused", %{tmp_dir: dir} do
    attached(dir)
    eventually(fn -> match?([_], queue(dir)) end)
    detached(dir, 1)

    read =
      eventually(fn ->
        read = seat_json(dir)
        if Enum.count(read["waiting"], & &1["reason"]) == 2, do: read
      end)

    assert %{"repo" => "demo", "seats" => 1, "free" => 0} = read
    assert [%{"seat" => 1, "gate" => "precommit", "tree" => "hhh"}] = read["holders"]

    assert [
             %{"place" => 1, "gate" => "mix attached", "class" => "lane", "resource" => "seats"},
             %{"place" => 2, "gate" => "precommit", "resource" => "seats"} = second
           ] = read["waiting"]

    assert second["seconds"] in 0..120
    assert second["reason"] =~ "all 1 lane-gate seats of demo are busy"

    {table, 0} = seat_queue(dir)
    assert table =~ ~r/^lane-gate: 1 of 1 seats of demo held, 2 waiting; /
    assert table =~ ~r/^seat 1 +precommit .* runs$/m
    assert table =~ ~r/^wait 2 +precommit +lane .* seats: all 1 lane-gate seats of demo are busy/m
  end

  @refusals %{
    "memory" =>
      "lagrange-runs.slice has 5000 MB of its 47104 MB less the reserve 4096 MB and 0 MB still due to admitted runs, under the 6144 MB of demo precommit; the host is busy",
    "promise" =>
      "MemAvailable 9000 MB less 6000 MB still due to admitted runs leaves 3000 MB, under the peak 4000 MB of demo precommit plus the reserve 2048 MB; the host is busy",
    "pressure" => "memory pressure 12.00 over the bound 5 (full avg10); the host is busy",
    "load" =>
      "2 idle cores of 64, below the floor of 8 (LANE_GATE_MIN_IDLE_CORES, load 60; 64 effective cores of 64 vCPUs, 0% stolen); the host is busy",
    "order" => "a landing check waits for the next free seat and goes first"
  }

  @tag scenario: "deployment/FR-12271/S2"
  test "each refusal is named by its resource", %{tmp_dir: dir} do
    now = System.os_time(:second)

    for {{resource, why}, n} <- Enum.with_index(@refusals),
        do:
          entry(dir, "3#{String.pad_leading("#{now - 60 + n}", 12, "0")}-ticket-#{resource}", [
            "precommit abc #{now}",
            why
          ])

    waiting = seat_json(dir)["waiting"]
    assert length(waiting) == map_size(@refusals)

    for w <- waiting do
      assert w["resource"] == w["run"]
      assert w["reason"] == String.replace(@refusals[w["run"]], "; the host is busy", "")
      assert w["seconds"] in 50..120
    end
  end

  @tag scenario: "deployment/FR-12271/S3"
  test "an account with no settings reads the queue and changes nothing", %{tmp_dir: dir} do
    conf = Path.join(dir, "homes/owner/.config/lagrange/lane-gate-demo.env")
    File.mkdir_p!(Path.dirname(conf))
    sourced = Path.join(dir, "sourced")
    File.write!(conf, [File.read!(Path.join(dir, "gate.env")), "touch #{sourced}\n"])
    {gone, 0} = System.cmd("sh", ["-c", "echo $$"])
    File.mkdir_p!(Path.join(dir, "logs/lane-gate-demo-runs/gone"))
    File.write!(Path.join(dir, "logs/lane-gate-demo-runs/gone/pid"), gone)
    entry(dir, "3000000000001-gone", ["precommit abc"])
    entry(dir, "3000000000001-ticket-old", ["precommit abc 1"])
    logs = Path.join(dir, "logs")
    before = Path.wildcard(Path.join(logs, "**"), match_dot: true)

    extra = [
      {"LAGRANGE_LANE_GATE_HOMES", Path.join(dir, "homes")},
      {"LAGRANGE_LANE_GATE_CONF", nil},
      {"HOME", Path.join(dir, "nobody")}
    ]

    assert %{"holders" => [_], "waiting" => []} = seat_json(dir, extra)
    refute File.exists?(sourced)
    assert Path.wildcard(Path.join(logs, "**"), match_dot: true) == before

    {out, 2} = seat_queue(dir, ["--json"], [{"LAGRANGE_LANE_GATE_HOMES", dir} | tl(extra)])
    assert out =~ "demo has no lane-gate seats on this host"
  end

  @tag scenario: "deployment/FR-12264/S1"
  test "a run in a shell call of an agent returns its place and the minutes to a seat, and keeps the place",
       %{tmp_dir: dir, holder: holder} do
    row = Enum.join(~w(2026-12-29T10:00:00Z demo precommit t 0 1 1 1 600 0 0 precommit), "\t")
    File.write!(Path.join(dir, "logs/runs.tsv"), String.duplicate(row <> "\n", 10))
    turn = fn ms -> [{"CLAUDECODE", "1"}, {"BASH_DEFAULT_TIMEOUT_MS", ms}] end

    {port, _} = attached(dir, turn.("4000"))
    said(port, "place 1, a seat in about 10 min. The place is kept")
    assert_receive {^port, {:exit_status, 75}}, 20_000
    assert [place] = queue(dir)

    assert detached(dir, 1) =~ ~r/ of demo queued 2$/m
    {port, _} = attached(dir, turn.("400000"))
    said(port, "waits for the first free seat")
    assert place in queue(dir)
    release(holder)
    assert_receive {^port, {:exit_status, 0}}, 60_000
    eventually(fn -> ran(dir) == ["ran attached main", "ran precommit 1"] end)
  end

  @tag scenario: "deployment/FR-12262/S3"
  test "a check host from before the tickets still takes the run", %{
    tmp_dir: dir,
    holder: holder
  } do
    release(holder)
    {port, _} = attached(dir, [{"LAGRANGE_MIX_SSH", Path.join(dir, "bin/old-ssh")}])
    assert_receive {^port, {:exit_status, 0}}, 60_000
    assert ran(dir) == ["ran attached main"]
  end

  defp load(dir, file, load),
    do: File.write!(Path.join(dir, file), "#{load} #{load} #{load} 1/100 1234\n")

  # A second check host with a seat and logs of its own, its load read from `second-load`.
  defp second(dir) do
    conf = Path.join(dir, "second.env")
    git(dir, ["clone", "-q", "demo.git", "second-clone"])
    File.mkdir_p!(Path.join(dir, "second-clone/deps"))

    File.write!(
      conf,
      dir
      |> Path.join("gate.env")
      |> File.read!()
      |> String.replace(Path.join(dir, "logs"), Path.join(dir, "second-logs"))
      |> String.replace(Path.join(dir, "clone"), Path.join(dir, "second-clone"))
    )

    [
      {"LAGRANGE_MIX_HOST", "gate@seat gate@second"},
      {"LAGRANGE_MIX_SSH", Path.join(dir, "bin/two-ssh")},
      {"LAGRANGE_MIX_CLASS", "land"},
      {"LAGRANGE_LANE_GATE_STAT", Path.join(dir, "stat0") <> ":" <> Path.join(dir, "stat0")},
      {"SECOND_CONF", conf},
      {"SECOND_LOAD", Path.join(dir, "second-load")}
    ]
  end

  # An attached precommit of a lane, one shot: what the entry printed and its exit.
  defp lane_claim(dir, repo, extra \\ []) do
    bundle = Path.join(dir, "claim.bundle")
    work = Path.join(dir, "work")
    claim = git(work, ["commit-tree", "main^{tree}", "-p", "main", "-m", "claim"])
    git(work, ["update-ref", "refs/heads/claim", claim])
    git(work, ["bundle", "create", "-q", bundle, "main..claim"])

    System.cmd("sh", ["-c", ~S|exec bash "$0" "$1" precommit < "$2"|, @gate, repo, bundle],
      env: env(dir, extra),
      stderr_to_stdout: true
    )
  end

  @goes_first "a landing check waits for the next free seat and goes first"

  for {short, id} <- [{"seats", "S1"}, {"load", "S2"}] do
    @tag scenario: ["deployment/FR-12308/S1", "deployment/FR-12308/S2"]
    test "a landing that waits on two hosts, the first short of #{short}, starts on the second once it has room",
         %{tmp_dir: dir, holder: holder} do
      if unquote(short) == "load" do
        release(holder)
        load(dir, "loadavg", 999)
      end

      load(dir, "second-load", 999)
      two = second(dir)
      {port, _} = attached(dir, two)
      said(port, "this run waits for the first free seat")

      assert {out, 75} = lane_claim(dir, "demo")
      assert out =~ @goes_first, out

      there = [{"LAGRANGE_LANE_GATE_CONF", two |> Map.new() |> Map.fetch!("SECOND_CONF")}]
      assert {out, 75} = lane_claim(dir, "demo", there)
      assert out =~ @goes_first, out
      assert ran(dir) == []

      load(dir, "second-load", "0.10")
      assert_receive {^port, {:exit_status, 0}}, 60_000
      assert ran(dir) == ["ran attached main"]
      assert queue(dir) == []
    end
  end

  @tag scenario: "deployment/FR-12308/S3"
  test "the kept place of a landing the host refused holds the lanes of another repository for a bounded time",
       %{tmp_dir: dir} do
    now = System.os_time(:second)
    name = fn since -> "2#{String.pad_leading("#{since}", 12, "0")}-ticket-land" end
    refused = "memory pressure 12.00 over the bound 5 (full avg10); the host is busy"
    waits = "a landing of demo waits for the host and goes first"

    entry(dir, name.(now - 60), ["mix abc #{now}", refused])
    assert {out, 75} = lane_claim(dir, "other")
    assert out =~ waits, out

    entry(dir, name.(now - 60), ["mix abc #{now - 100}", refused])
    assert {out, _} = lane_claim(dir, "other")
    refute out =~ waits, out
    File.rm!(Path.join([dir, "logs/lane-gate-demo-queue", name.(now - 60)]))

    entry(dir, name.(now - 1900), ["mix abc #{now}", refused])
    assert {out, _} = lane_claim(dir, "other")
    refute out =~ waits, out
  end
end
