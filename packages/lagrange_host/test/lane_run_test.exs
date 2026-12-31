# protects: testing/FR-1554 an agent sends a focused run of its worktree to a lane-gate seat without a build:
# the bundle holds the tree with its uncommitted files, the worktree's index, branch and refs stay, a busy seat is
# waited on, and nothing runs here; a spill host that refuses without a seat fails closed (testing/FR-9162/S6);
# testing/FR-12290 the accounts of a repository share the memory of its runs; deployment/FR-12314 no exit 1 without a
# run.
defmodule LagrangeHost.LaneRunTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 60_000

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @script Path.join(@role, "files/lagrange-lane-run")

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@localhost"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@localhost"},
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"}
  ]

  # The seat: records each ask and the bundle it got, then answers the next code of $STUB_CODES (the last one
  # repeats). A --detach run answers with run 7; `attach 7` waits $STUB_ATTACH_S seconds, then ends with
  # $STUB_ATTACH_CODE. Any mix, elixir or erl started here is recorded.
  @bins %{
    "ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    n=$(( $(wc -l < "$STUB_LOG.asks" 2>/dev/null || echo 0) + 1 ))
    echo "ask $n $*" >> "$STUB_LOG.asks"
    args=" $* "
    case "$args" in *" attach 7 "*)
      sleep "${STUB_ATTACH_S:-0}" > /dev/null 2>&1
      echo "lane-gate: run 7 of p, gate G, tree T, exit ${STUB_ATTACH_CODE:-0}" >&2
      exit "${STUB_ATTACH_CODE:-0}" ;;
    esac
    cat > "$STUB_LOG.bundle"
    set -- $STUB_CODES
    code=${!#}
    [ "$n" -gt $# ] || code=${!n}
    echo "seat output $n"
    case "${STUB_SEAT:-}:$code" in
      :75 | :255) ;;
      none:*) ;;
      :2) echo "lagrange-lane-gate: usage: lagrange-lane-gate REPO GATE" >&2 ;;
      *) echo "lane-gate: seat 1 of p runs tree T" >&2 ;;
    esac
    case "$code:$args" in 0:*" --detach "*) echo "lane-gate: run 7 of p ${STUB_STATE:-detached}" ;; esac
    exit "$code"
    """,
    "mix" => "#!/bin/sh\necho \"mix $*\" >> \"$STUB_LOG.local\"\nexit 0\n",
    "elixir" => "#!/bin/sh\necho \"elixir $*\" >> \"$STUB_LOG.local\"\nexit 0\n",
    "erl" => "#!/bin/sh\necho \"erl $*\" >> \"$STUB_LOG.local\"\nexit 0\n"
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
    File.write!(Path.join(work, ".gitignore"), "_build/\n")
    git(dir, ["init", "-q", "-b", "main", work])
    git(dir, ["-C", work, "add", "-A"])
    git(dir, ["-C", work, "commit", "-q", "-m", "one"])
    git(dir, ["clone", "-q", "--bare", work, Path.join(dir, "demo.git")])
    git(dir, ["-C", work, "remote", "add", "origin", Path.join(dir, "demo.git")])
    git(dir, ["-C", work, "fetch", "-q", "origin"])
    git(dir, ["-C", work, "checkout", "-q", "-b", "lane"])

    File.write!(Path.join(dir, "lane-run.env"), """
    LANE_RUN_HOST="${TEST_HOSTS:-seat}"
    LANE_RUN_SSH=#{Path.join(bin, "ssh")}
    LANE_RUN_POLL_S=0
    """)

    %{bin: bin, work: work, log: Path.join(dir, "stub")}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    String.trim(out)
  end

  defp run(ctx, codes, args, hosts \\ "seat") do
    System.cmd("bash", [@script, "p" | args],
      cd: ctx.work,
      env: run_env(ctx, codes, hosts),
      stderr_to_stdout: true
    )
  end

  defp run_env(%{tmp_dir: dir, bin: bin, log: log}, codes, hosts) do
    @git_env ++
      [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_LANE_RUN_CONF", Path.join(dir, "lane-run.env")},
        {"STUB_LOG", log},
        {"STUB_CODES", Enum.join(codes, " ")},
        {"TEST_HOSTS", hosts}
      ]
  end

  defp asks(log) do
    case File.read(log <> ".asks") do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp refs(work), do: git(work, ["for-each-ref", "--format=%(refname) %(objectname)"])

  @tag scenario: "testing/FR-1554/S1"
  test "an uncommitted edit is tested", %{tmp_dir: dir, work: work, log: log} = ctx do
    File.write!(Path.join(work, "lib/a.ex"), "edited\n")
    File.write!(Path.join(work, "lib/new.ex"), "untracked\n")
    status = git(work, ["status", "--porcelain"])
    index = File.read!(Path.join(work, ".git/index"))
    before = refs(work)

    {out, 0} = run(ctx, [0], ["test:packages/p/test/a_test.exs"])

    assert out =~ "seat output 1"
    assert ["ask 1 seat lagrange-lane-gate p test:packages/p/test/a_test.exs"] = asks(log)

    check = Path.join(dir, "check")
    git(dir, ["clone", "-q", Path.join(dir, "demo.git"), check])
    [head | _] = check |> git(["bundle", "list-heads", log <> ".bundle"]) |> String.split()
    git(check, ["fetch", "-q", log <> ".bundle", "refs/heads/lane-run:refs/heads/sent"])
    assert git(check, ["show", "sent:lib/a.ex"]) == "edited"
    assert git(check, ["show", "sent:lib/new.ex"]) == "untracked"
    assert git(check, ["rev-parse", "sent"]) == head

    assert File.read!(Path.join(work, ".git/index")) == index
    assert git(work, ["status", "--porcelain"]) == status
    assert git(work, ["symbolic-ref", "HEAD"]) == "refs/heads/lane"
    assert refs(work) == before
  end

  @tag scenario: "testing/FR-1554/S2"
  test "a busy seat is waited on and never run here", %{log: log} = ctx do
    {_out, code} = run(ctx, [75, 75, 0], ["test:packages/p/test/a_test.exs", "--wait", "120"])

    assert code == 0

    assert [
             _,
             _,
             "ask 3 seat lagrange-lane-gate p test:packages/p/test/a_test.exs --detach",
             "ask 4 seat lagrange-lane-gate p attach 7"
           ] = asks(log)

    refute File.exists?(log <> ".local")
  end

  @tag scenario: "testing/FR-1554/S3"
  test "an expired wait is refused", %{log: log} = ctx do
    {out, code} = run(ctx, [75], ["test:packages/p/test/a_test.exs", "--wait", "0"])

    assert code == 75
    assert out =~ "nothing ran here"
    assert length(asks(log)) == 1
    refute File.exists?(log <> ".local")
  end

  @tag scenario: "testing/FR-1554/S4"
  test "the gate's own red is its exit", %{log: log} = ctx do
    {_out, code} = run(ctx, [2], ["test:packages/p/test/a_test.exs"])

    assert code == 2
    assert length(asks(log)) == 1
  end

  test "a seat precommit that passes is the verdict lane.push reads", %{work: work} = ctx do
    tree = git(work, ["rev-parse", "HEAD^{tree}"])

    {_out, 1} = run(ctx, [1], ["precommit"])
    assert Gatehouse.Verdicts.fetch(work, tree, "precommit") == nil

    {_out, 0} = run(ctx, [0], ["test:packages/p/test/a_test.exs"])
    assert Gatehouse.Verdicts.fetch(work, tree, "precommit") == nil

    {_out, 0} = run(ctx, [0], ["precommit"])

    assert %{"status" => "ok", "source" => "seat seat"} =
             Gatehouse.Verdicts.fetch(work, tree, "precommit")
  end

  test "a run past its wait exits 75 and the same command waits on that run again",
       %{log: log} = ctx do
    lane_run = fn wait, attach_s ->
      System.cmd("bash", [@script, "p", "precommit", "--wait", wait],
        cd: ctx.work,
        env: run_env(ctx, [0], "seat") ++ [{"STUB_ATTACH_S", attach_s}],
        stderr_to_stdout: true
      )
    end

    {out, 75} = lane_run.("1", "30")
    assert out =~ "run 7 of p on seat is still running after 1 s; rerun the same command"

    assert asks(log) == [
             "ask 1 seat lagrange-lane-gate p precommit --detach",
             "ask 2 seat lagrange-lane-gate p attach 7"
           ]

    {out, 0} = lane_run.("60", "0")
    assert out =~ "exit 0"
    assert Enum.drop(asks(log), 2) == ["ask 3 seat lagrange-lane-gate p attach 7"]

    File.rm!(log <> ".asks")
    {_out, 0} = lane_run.("60", "0")

    assert asks(log) == [
             "ask 1 seat lagrange-lane-gate p precommit --detach",
             "ask 2 seat lagrange-lane-gate p attach 7"
           ]
  end

  defp waited(ctx, wait, extra, umask \\ "022") do
    args = [@script, "p", "precommit", "--wait", wait]

    System.cmd("sh", ["-c", ~S|umask "$0"; exec bash "$@"|, umask | args],
      cd: ctx.work,
      env: run_env(ctx, [0], "seat") ++ extra,
      stderr_to_stdout: true
    )
  end

  @going [{"STUB_ATTACH_S", "30"}]

  @tag scenario: "testing/FR-12290/S1"
  test "the memory of a run is open to the group whatever the umask", ctx do
    runs = Path.join(ctx.work, ".git/lagrange-lane-run")
    File.mkdir!(runs)
    File.chmod!(runs, 0o755)
    {gid, 0} = System.cmd("id", ["-g"])
    File.chgrp!(runs, gid |> String.trim() |> String.to_integer())

    {_out, 75} = waited(ctx, "1", @going, "077")

    assert Bitwise.band(File.stat!(runs).mode, 0o2070) == 0o2070
    assert [state] = File.ls!(runs)
    assert Bitwise.band(File.stat!(Path.join(runs, state)).mode, 0o060) == 0o060
  end

  @tag scenario: "testing/FR-12290/S2"
  test "a memory closed to this account is said and kept in its own place", ctx do
    runs = Path.join(ctx.work, ".git/lagrange-lane-run")
    File.mkdir!(runs)
    File.chmod!(runs, 0o555)
    home = [{"XDG_STATE_HOME", Path.join(ctx.tmp_dir, "state")}]

    {out, 75} = waited(ctx, "1", home ++ @going)
    assert [_] = Regex.scan(~r/^lagrange-lane-run: #{runs} is closed to .*$/m, out), out

    {_out, 0} = waited(ctx, "60", home)
    asks = Enum.join(asks(ctx.log), "\n")
    assert [_] = Regex.scan(~r/--detach/, asks), asks
    assert asks =~ ~r/attach 7\z/
  end

  test "a memory that names a host the settings do not is not followed", ctx do
    {_out, 75} = waited(ctx, "1", @going)
    [state] = Path.wildcard(Path.join(ctx.work, ".git/lagrange-lane-run/*"))
    File.write!(state, "-oProxyCommand=x 7\n")
    File.rm!(ctx.log <> ".asks")

    {_out, 0} = waited(ctx, "60", [])
    assert ["ask 1 seat lagrange-lane-gate p precommit --detach", _] = asks(ctx.log)
  end

  @tag scenario: "deployment/FR-12314/S3"
  test "an exit 1 with no seat is no verdict", ctx do
    lost = fn codes, args ->
      System.cmd("bash", [@script, "p", "precommit" | args],
        cd: ctx.work,
        env: run_env(ctx, codes, "seat") ++ [{"STUB_SEAT", "none"}],
        stderr_to_stdout: true
      )
    end

    {out, 255} = lost.([1], [])
    assert out =~ "nothing ran here"

    File.rm!(ctx.log <> ".asks")
    {_out, 0} = lost.([1, 0], ["--wait", "60"])
    assert length(asks(ctx.log)) == 3
  end

  @gate_arg "test:packages/p/test/a_test.exs"

  @tag scenario: "testing/FR-9162/S1"
  test "a busy first host spills the run to the next with --fallback", %{log: log} = ctx do
    {out, code} = run(ctx, [75, 3], [@gate_arg], "seat other")

    assert code == 3
    assert out =~ "every seat of p on seat is busy; the run spills to other"
    assert out =~ "seat output 2"

    assert asks(log) == [
             "ask 1 seat lagrange-lane-gate p #{@gate_arg}",
             "ask 2 other lagrange-lane-gate p #{@gate_arg} --fallback"
           ]

    refute File.exists?(log <> ".local")
  end

  @tag scenario: "testing/FR-9162/S2"
  test "a free first host takes the run and the next is never asked", %{log: log} = ctx do
    {_out, 0} = run(ctx, [0], [@gate_arg], "seat other")
    assert asks(log) == ["ask 1 seat lagrange-lane-gate p #{@gate_arg}"]
  end

  @tag scenario: "testing/FR-9162/S3"
  test "every host busy: each round asks the first host first", %{log: log} = ctx do
    {out, code} = run(ctx, [75, 75, 75, 255], [@gate_arg, "--wait", "1"], "seat other")

    assert code == 75
    assert out =~ "every seat of p on seat is busy and the wait of 1 s is over; nothing ran here"
    assert hosts_asked(log) == ~w(seat other seat other)

    File.rm!(log <> ".asks")
    {out, 0} = run(ctx, [255, 75, 0], [@gate_arg, "--wait", "60"], "seat other")
    assert out =~ "seat does not answer; the run spills to other"
    assert hosts_asked(log) == ~w(seat other seat seat)
  end

  @tag scenario: "testing/FR-9162/S6"
  test "a next host whose lane-gate does not know --fallback fails closed", %{log: log} = ctx do
    {out, code} = run(ctx, [75, 2], [@gate_arg, "--wait", "60"], "seat other")

    assert code == 2

    assert [_] =
             Regex.scan(
               ~r/^lagrange-lane-run: other refused the spilled run with exit 2 and took no seat: .*--fallback.*converge other or drop it from the check hosts$/m,
               out
             ),
           out

    assert hosts_asked(log) == ~w(seat other)
  end

  defp hosts_asked(log), do: Enum.map(asks(log), &(&1 |> String.split() |> Enum.at(2)))

  @tag scenario: "testing/FR-9162/S1"
  test "a run a seat took is its result, even an exit 75, and never spills", %{log: log} = ctx do
    {_out, code} =
      System.cmd("bash", [@script, "p", @gate_arg],
        cd: ctx.work,
        env: run_env(ctx, [75], "seat other") ++ [{"STUB_SEAT", "1"}],
        stderr_to_stdout: true
      )

    assert code == 75
    assert length(asks(log)) == 1
  end

  @tag scenario: "testing/FR-9162/S5"
  test "the role writes every check host into the client's settings", %{tmp_dir: dir} do
    dest = Path.join(dir, "rendered.env")

    {out, 0} =
      System.cmd(
        Path.join(LagrangeHost.priv(), "bin/render.sh"),
        [
          Path.join(@role, "templates/lane-run.env.j2"),
          dest,
          "@" <> Path.join(@role, "defaults/main.yml"),
          JSON.encode!(%{
            "lagrange_loop_check_hosts" => [
              %{"host" => "gate@178.0.0.1", "repos" => ["lagrange"]},
              %{"host" => "dev1@130.0.0.1", "repos" => ["lagrange"]}
            ]
          })
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert File.read!(dest) =~ "LANE_RUN_HOST=\"gate@178.0.0.1 dev1@130.0.0.1\"\n", out
    assert File.read!(dest) =~ "LANE_RUN_KEY=/etc/lagrange/check-host.key\n"

    gate_env = File.read!(Path.join(@role, "templates/lane-gate.env.j2"))
    assert gate_env =~ "LANE_GATE_FALLBACK_CPU_MAX_PCT={{ lagrange_loop_fallback_cpu_max_pct"

    defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
    assert defaults["lagrange_loop_fallback_cpu_max_pct"] == 85
  end
end
