# protects: testing/FR-1554 an agent sends a focused run of its worktree to a lane-gate seat without a build:
# the bundle holds the tree with its uncommitted files, the worktree's index, branch and refs stay, a busy seat is
# waited on, a busy first check host passes the run to the next as a fallback (testing/FR-9162), and nothing runs
# here.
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
  # repeats). Any mix, elixir or erl started here is recorded.
  @bins %{
    "ssh" => ~S"""
    #!/bin/bash
    while [ "${1#-}" != "$1" ]; do case "$1" in -i | -o) shift ;; esac; shift; done
    n=$(( $(wc -l < "$STUB_LOG.asks" 2>/dev/null || echo 0) + 1 ))
    echo "ask $n $*" >> "$STUB_LOG.asks"
    cat > "$STUB_LOG.bundle"
    set -- $STUB_CODES
    code=${!#}
    [ "$n" -gt $# ] || code=${!n}
    echo "seat output $n"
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
    LANE_RUN_HOST=seat
    LANE_RUN_SSH=#{Path.join(bin, "ssh")}
    LANE_RUN_POLL_S=0
    """)

    %{bin: bin, work: work, log: Path.join(dir, "stub")}
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, env: @git_env, stderr_to_stdout: true)
    String.trim(out)
  end

  defp run(%{tmp_dir: dir, bin: bin, work: work, log: log}, codes, args) do
    env =
      @git_env ++
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_LANE_RUN_CONF", Path.join(dir, "lane-run.env")},
          {"STUB_LOG", log},
          {"STUB_CODES", Enum.join(codes, " ")}
        ]

    System.cmd("bash", [@script, "p" | args], cd: work, env: env, stderr_to_stdout: true)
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
    assert length(asks(log)) == 3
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

  defp second_host(%{tmp_dir: dir, bin: bin}) do
    File.write!(Path.join(dir, "lane-run.env"), """
    LANE_RUN_HOST="seat second"
    LANE_RUN_SSH=#{Path.join(bin, "ssh")}
    LANE_RUN_POLL_S=0
    """)
  end

  @gate "test:packages/p/test/a_test.exs"

  @tag scenario: "testing/FR-9162/S1"
  test "a busy first host passes the run to the next as a fallback", %{log: log} = ctx do
    second_host(ctx)

    {out, 0} = run(ctx, [75, 0], [@gate])

    assert asks(log) == [
             "ask 1 seat lagrange-lane-gate p #{@gate}",
             "ask 2 second lagrange-lane-gate p #{@gate} --fallback"
           ]

    assert out =~ "seat cannot take the run; asking second"
    refute File.exists?(log <> ".local")
  end

  @tag scenario: "testing/FR-9162/S2"
  test "a first host that takes the run or reds it is the only one asked", %{log: log} = ctx do
    second_host(ctx)

    assert {_, 2} = run(ctx, [2], [@gate])
    assert asks(log) == ["ask 1 seat lagrange-lane-gate p #{@gate}"]
  end

  @tag scenario: "testing/FR-9162/S3"
  test "every host busy waits the round and then refuses", %{log: log} = ctx do
    second_host(ctx)

    {out, 75} = run(ctx, [75], [@gate, "--wait", "0"])

    assert asks(log) == [
             "ask 1 seat lagrange-lane-gate p #{@gate}",
             "ask 2 second lagrange-lane-gate p #{@gate} --fallback"
           ]

    assert out =~ "every seat of p on seat second is busy"
    refute File.exists?(log <> ".local")
  end

  @tag scenario: "testing/FR-9162/S3"
  test "a first host that does not answer passes the run on, and none answering is 255",
       %{log: log} = ctx do
    second_host(ctx)

    assert {_, 0} = run(ctx, [255, 0], [@gate])
    assert length(asks(log)) == 2
    File.rm!(log <> ".asks")
    assert {out, 255} = run(ctx, [255], [@gate, "--wait", "60"])
    assert length(asks(log)) == 2
    assert out =~ "no check host answered: seat second"
  end

  @tag scenario: "testing/FR-9162/S4"
  test "the role writes every check host in order, the first the primary", %{tmp_dir: dir} do
    dest = Path.join(dir, "out.env")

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
              %{"host" => "gate@130.0.0.1", "repos" => ["lagrange"]}
            ]
          })
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert File.read!(dest) =~ "LANE_RUN_HOST=\"gate@178.0.0.1 gate@130.0.0.1\"\n", out
  end
end
