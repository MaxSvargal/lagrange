defmodule LagrangeHost.LoopHostTrainqTest do
  # protects: deployment/FR-1624 the train queue's script is tracked in the
  # loop_host role, keeps its verbs (add, priority, the hotfix dry run, status)
  # and its event lines in a sandbox run, and the role installs it as a unit of
  # the queue's account with its timer and its state directory where it is;
  # deployment/FR-1625 the collector writes the queue's state for the health
  # pass, names a state it cannot read, and the health service runs it.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @script Path.join(@role, "files/lagrange-trainq")
  @collector Path.join(@role, "files/lagrange-health-trainq")
  @event ~r/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ /

  # origin.git: main at c2; lane/a on c2 (a fast-forward), lane/m on c1 (a clean merge),
  # lane/c on c1 changing c2's line (a conflict). base is the queue's clone of it.
  defp sandbox(dir) do
    origin = Path.join(dir, "origin.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare -b main #{origin}))
    git(~w(clone -q #{origin} #{work}))

    commit = fn file, text, msg ->
      File.write!(Path.join(work, file), text)
      git(~w(add #{file}), cd: work)
      git(~w(commit -q -m #{msg}), cd: work)
    end

    git(~w(checkout -q -b main), cd: work)
    commit.("f.txt", "one\n", "c1")
    git(~w(checkout -q -b lane/m), cd: work)
    commit.("m.txt", "m\n", "m")
    git(~w(checkout -q -b lane/c main), cd: work)
    commit.("f.txt", "three\n", "c")
    git(~w(checkout -q main), cd: work)
    commit.("f.txt", "two\n", "c2")
    git(~w(checkout -q -b lane/a), cd: work)
    commit.("a.txt", "a\n", "a")
    git(~w(push -q origin main lane/a lane/m lane/c), cd: work)
    git(~w(clone -q #{origin} #{Path.join(dir, "base")}))
    origin
  end

  defp trainq(dir, args, env \\ []) do
    System.cmd("bash", [@script | args],
      env:
        [
          {"TRAINQ_SIM", "1"},
          {"TRAINQ_ROOT", Path.join(dir, "orch")},
          {"TRAINQ_BASE", Path.join(dir, "base")},
          {"TRAINQ_GATE_SSH", "echo gate"},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp events(dir),
    do:
      dir |> Path.join("orch/trainq/events.log") |> File.read!() |> String.split("\n", trim: true)

  defp entries(dir, sub), do: Path.wildcard(Path.join([dir, "orch/trainq", sub, "*.entry"]))

  @tag scenario: "deployment/FR-1624/S2"
  test "add writes one entry per repository and a QUEUED line, and refuses what the queue cannot take",
       %{tmp_dir: dir} do
    sandbox(dir)

    assert {out, 0} =
             trainq(dir, [
               "add",
               "lane/a",
               "--approve",
               "c1 c2",
               "--note",
               "n",
               "--priority",
               "loop"
             ])

    assert out =~ ~r/^queued lagrange \d{8}T\d{6}-lane_a\n$/
    assert [entry] = entries(dir, "queue")
    text = File.read!(entry)
    assert text =~ "REPO=lagrange\nBRANCH=lane/a\n"
    assert text =~ "APPROVE=c1\\ c2\n"
    assert text =~ "PRIORITY=loop\n"

    assert {_, 0} = trainq(dir, ["add", "lane/m", "--repo", "resher"])
    assert [_] = entries(dir, "resher/queue")

    assert {out, 2} = trainq(dir, ["add", "lane/m", "--repo", "resher", "--rehearse", "x"])
    assert out =~ "RESHER trains have none"
    assert {out, 2} = trainq(dir, ["add", "lane/zz"])
    assert out =~ "no origin/lane/zz in lagrange"
    assert {_, 2} = trainq(dir, ["add", "lane/a", "--priority", "high"])

    assert [queued, rs] = events(dir)
    assert queued =~ @event
    assert queued =~ ~r/Z QUEUED lane\/a approve=\[c1 c2\] rehearse=\[\] priority=loop$/
    assert rs =~ ~r/Z resher: QUEUED lane\/m approve=\[\] rehearse=\[\]$/
  end

  @tag scenario: "deployment/FR-1624/S2"
  @tag :flock
  test "priority rewrites only the entry's PRIORITY line and keeps its mtime", %{tmp_dir: dir} do
    sandbox(dir)
    {_, 0} = trainq(dir, ["add", "lane/a", "--priority", "loop"])
    [entry] = entries(dir, "queue")
    File.touch!(entry, 1_764_000_000)
    id = Path.basename(entry, ".entry")

    assert {out, 0} = trainq(dir, ["priority", id, "none"])
    assert out == "priority lagrange #{id} none\n"
    refute File.read!(entry) =~ "PRIORITY="
    assert File.stat!(entry, time: :posix).mtime == 1_764_000_000
    assert List.last(events(dir)) =~ ~r/Z PRIORITY #{id} none by \S+$/
    assert {_, 3} = trainq(dir, ["priority", "nope", "loop"])
  end

  @tag scenario: "deployment/FR-1624/S3"
  test "the hotfix dry run prints the plan and changes no main; a conflict is refused and logged",
       %{tmp_dir: dir} do
    origin = sandbox(dir)
    main = git(~w(rev-parse main), cd: origin)
    lane_a = git(~w(rev-parse lane/a), cd: origin)

    assert {out, 0} = trainq(dir, ["hotfix", "h1", "lane/a"], [{"TRAINQ_DRY", "1"}])
    assert out =~ "DRY hotfix h1: lane/a onto main #{main} by fast-forward -> #{lane_a};"

    assert out =~
             "start: echo gate lagrange prepush --wait --grant=orchestrator --commit=#{lane_a}"

    assert out =~ "would be requeued [ ] left held [ ]"

    assert {out, 0} = trainq(dir, ["hotfix", "h2", "lane/m"], [{"TRAINQ_DRY", "1"}])
    assert out =~ ~r/DRY hotfix h2: lane\/m onto main #{main} by merge -> [0-9a-f]{40};/

    assert {out, 3} = trainq(dir, ["hotfix", "h3", "lane/c"], [{"TRAINQ_DRY", "1"}])
    assert out =~ "does not merge onto main #{main} without conflicts"
    assert {out, 2} = trainq(dir, ["hotfix", "h4", "lane/a", "--bad"], [{"TRAINQ_DRY", "1"}])
    assert out =~ "bad arg --bad"

    assert git(~w(rev-parse main), cd: origin) == main
    assert [conflict] = events(dir)
    assert conflict =~ @event
    assert conflict =~ ~r/Z HOTFIX-CONFLICT h3 lane\/c on #{String.slice(main, 0, 12)}$/
  end

  @tag scenario: "deployment/FR-1624/S4"
  test "status names each repository's slots, queue, held entries and the last events", %{
    tmp_dir: dir
  } do
    sandbox(dir)
    {_, 0} = trainq(dir, ["add", "lane/a", "--approve", "c1", "--priority", "loop"])
    {_, 0} = trainq(dir, ["add", "lane/m", "--repo", "resher"])
    File.write!(Path.join(dir, "orch/trainq/resher/flight/NAME"), "rstrain7-1128\n")

    assert {out, 0} = trainq(dir, ["status"])

    assert out =~
             "== lagrange\nflight: none\nnext: none\nhalf: none\nqueue:\n  lane/a [c1] priority=loop\nsplit (next trains, smallest first):\nculprit searches:\nheld:\n"

    assert out =~ "== resher\nflight: rstrain7-1128\n"
    assert out =~ "queue:\n  lane/m []\n"
    assert out =~ ~r/Z resher: QUEUED lane\/m approve=\[\] rehearse=\[\]\n$/
    assert {out, 2} = trainq(dir, ["nope"])
    assert out =~ "usage: add|priority|intake|status"
  end

  @systemctl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  echo active
  """

  defp collect(dir, state) do
    stub = Path.join(dir, "systemctl")
    File.write!(stub, @systemctl)
    File.chmod!(stub, 0o755)
    out = Path.join(dir, "units")

    {_, status} =
      System.cmd(@collector, [out, "lagrange-trainq.service", state],
        env: [{"LAGRANGE_SYSTEMCTL", stub}, {"STUB_LOG", Path.join(dir, "log")}],
        stderr_to_stdout: true
      )

    {status, out}
  end

  @tag scenario: "deployment/FR-1625/S1"
  @tag :flock
  test "the collector writes the unit, each repository's queue and the events' tail", %{
    tmp_dir: dir
  } do
    state = Path.join(dir, "trainq")

    for d <- ~w(queue split/g1 flight resher/queue resher/flight),
        do: File.mkdir_p!(Path.join(state, d))

    for {f, t} <- [{"queue/e1.entry", 1_764_000_300}, {"split/g1/e2.entry", 1_764_000_100}] do
      File.write!(Path.join(state, f), "BRANCH=x\n")
      File.touch!(Path.join(state, f), t)
    end

    File.write!(Path.join(state, "resher/flight/NAME"), "rstrain7-1128\n")
    File.touch!(Path.join(state, "resher/pause"))

    File.write!(
      Path.join(state, "events.log"),
      "2026-11-28T10:00:00Z QUEUED lane/x approve=[] rehearse=[]\n"
    )

    assert {0, out} = collect(dir, state)

    assert File.read!(Path.join(out, "trainq.txt")) ==
             """
             state #{state}
             unit lagrange-trainq.service active
             repo lagrange queued=2 oldest=1764000100 flight=none next=none half=none culprit=0 paused=0
             repo resher queued=0 oldest=- flight=rstrain7-1128 next=none half=none culprit=0 paused=1
             events
             2026-11-28T10:00:00Z QUEUED lane/x approve=[] rehearse=[]
             """

    assert File.read!(Path.join(dir, "log")) =~
             "show -p ActiveState --value lagrange-trainq.service"

    assert {0, ^out} = collect(dir, Path.join(dir, "gone"))
    assert File.read!(Path.join(out, "unread-trainq.txt")) =~ "no state directory"
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1624/S1"
  test "the role installs the script, the unit of the queue's account and its timer, and the health collector",
       %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_unit_dir" => units,
        "lagrange_steward_etc" => Path.join(dir, "etc"),
        "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
        "lagrange_health_units_script" => Path.join(bin, "lagrange-health-units"),
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_health_trainq_script" => Path.join(bin, "lagrange-health-trainq"),
        "lagrange_health_accounts" => ["dev1"],
        "lagrange_trainq_account" => "dev2",
        "lagrange_trainq_script" => Path.join(bin, "lagrange-trainq")
      },
      ["trainq.yml", "health.yml"],
      []
    )

    assert File.read!(Path.join(bin, "lagrange-trainq")) == File.read!(@script)
    assert File.stat!(Path.join(bin, "lagrange-trainq")).mode |> Bitwise.band(0o111) != 0
    assert File.stat!(Path.join(bin, "lagrange-health-trainq")).mode |> Bitwise.band(0o111) != 0

    service = File.read!(Path.join(units, "lagrange-trainq.service"))
    assert service =~ "User=dev2\n"
    assert service =~ "Environment=HOME=/home/dev2\n"
    assert service =~ "Environment=TRAINQ_DIR=/home/dev2/orch/trainq\n"
    assert service =~ "WorkingDirectory=/home/dev2/orch\n"
    assert service =~ "ExecStart=/bin/bash -lc 'exec #{bin}/lagrange-trainq daemon'\n"
    assert service =~ "KillMode=process\n"

    timer = File.read!(Path.join(units, "lagrange-trainq.timer"))
    assert timer =~ "OnUnitInactiveSec=5min\n"
    assert timer =~ "Unit=lagrange-trainq.service\n"

    assert File.read!(Path.join(units, "lagrange-health.service")) =~
             "ExecStartPre=+#{bin}/lagrange-health-trainq /run/lagrange-health lagrange-trainq.service /home/dev2/orch/trainq\n"
  end
end
