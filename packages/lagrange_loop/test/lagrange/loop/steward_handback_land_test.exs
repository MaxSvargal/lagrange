defmodule Lagrange.Loop.StewardHandbackLandTest do
  # protects: the steward ships a lane its report marks done, relaunches it once with a merge
  # pass on a conflict, hands a second conflict or a red to the orchestrator, keeps the last
  # landing's output and asks once about lanes left for later over an hour (coding-loop/FR-12461);
  # coding-loop/FR-12474 the landing and the pass's own duties run apart; coding-loop/FR-12475 a
  # lane with no launch of its own starts by the host's command
  # coding-loop/FR-12493 a lane another recent branch holds is left to who lands that one
  # guards: Lagrange.Loop.Steward.HandbackLand
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Steward.HandbackLand

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @git_env)
    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    reports = Path.join(dir, "lanes")
    File.mkdir_p!(reports)
    git(~w(init -q --bare --initial-branch=main #{origin}), dir)
    git(~w(init -q --initial-branch=main #{root}), dir)
    git(["remote", "add", "origin", origin], root)
    File.write!(Path.join(root, "a.txt"), "a\n")
    git(~w(add a.txt), root)
    git(~w(commit -q -m base), root)
    git(~w(push -q origin main), root)
    git(~w(checkout -q -b lane/one), root)
    File.write!(Path.join(root, "one.txt"), "one\n")
    git(~w(add one.txt), root)
    git(~w(commit -q -m one), root)
    git(~w(push -q origin lane/one), root)
    git(~w(checkout -q main), root)
    %{root: root, reports: reports, tip: git(~w(rev-parse lane/one), root)}
  end

  defp report(ctx, name, lines),
    do: File.write!(Path.join(ctx.reports, name <> ".report"), Enum.join(lines, "\n") <> "\n")

  defp last(ctx, name),
    do:
      ctx.reports
      |> Path.join(name <> ".report")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> List.last()

  defp opts(ship, launch \\ fn _, _, _ -> :ok end) do
    me = self()

    [
      ship: fn _root, refs ->
        send(me, {:ship, refs})
        ship.()
      end,
      launch: fn root, dir, name ->
        send(me, {:launch, name})
        launch.(root, dir, name)
      end,
      alert: fn attrs -> send(me, {:alert, attrs}) end,
      close: fn key -> send(me, {:close, key}) end
    ]
  end

  defp live(ctx, box \\ "x") do
    git(~w(checkout -q lane/one), ctx.root)
    path = Path.join(ctx.root, "openspec/changes/c/tasks.md")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "- [#{box}] 1.1 First.\n- [ ] 1.2 Next.\n")
    git(~w(add openspec), ctx.root)
    git(~w(commit -q -m tasks), ctx.root)
    git(~w(checkout -q main), ctx.root)
    tree = Path.join(ctx.tmp_dir, "tree")
    git(["worktree", "add", "-q", tree, "lane/one"], ctx.root)
    %{tree: tree, tip: git(~w(rev-parse HEAD), tree)}
  end

  @tag scenario: "coding-loop/FR-12414/S1"
  test "a working lane's ticked commit is shipped by its id, once, and nothing of the lane changes",
       ctx do
    %{tree: tree, tip: tip} = live(ctx)
    File.write!(Path.join(tree, "half.txt"), "half\n")
    report(ctx, "one", ["one-READY #{ctx.tip}"])
    opts = opts(fn -> {"landed: #{tip} at abc123\n", 0} end)

    assert HandbackLand.check(ctx.root, ctx.reports, opts) == [{"one", "landed abc123"}]
    assert_received {:ship, [^tip]}
    assert last(ctx, "one") == "one-READY #{ctx.tip}"
    assert git(~w(rev-parse HEAD), tree) == tip
    assert git(~w(status --porcelain), tree) == "?? half.txt"

    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    refute_received {:ship, _}
    refute_received {:launch, _}
  end

  @tag scenario: "coding-loop/FR-12493/S1"
  test "a finished branch inside a recent batch waits, and lands once that batch is old",
       ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    opts = opts(fn -> {"landed: lane/one at abc123\n", 0} end)
    batch!(ctx, DateTime.utc_now())

    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    refute_received {:ship, _}

    batch!(ctx, DateTime.add(DateTime.utc_now(), -7, :hour))
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == [{"one", "one-LANDED abc123"}]
  end

  @tag scenario: "coding-loop/FR-12493/S2"
  test "a branch another reported branch is stacked on lands on its own", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    report(ctx, "batch", ["working"])
    batch!(ctx, DateTime.utc_now())
    opts = opts(fn -> {"landed: lane/one at abc123\n", 0} end)

    assert HandbackLand.check(ctx.root, ctx.reports, opts) == [{"one", "one-LANDED abc123"}]
  end

  # `lane/batch` holds the lane's commit under one committed `at`.
  defp batch!(ctx, at) do
    env = [{"GIT_COMMITTER_DATE", DateTime.to_iso8601(at)} | @git_env]
    commit = ["commit-tree", "lane/one^{tree}", "-p", "lane/one", "-m", "batch"]
    {sha, 0} = System.cmd("git", commit, cd: ctx.root, env: env)

    git(
      ["push", "-q", "--force", "origin", String.trim(sha) <> ":refs/heads/lane/batch"],
      ctx.root
    )
  end

  @tag scenario: "coding-loop/FR-12414/S2"
  test "a refused tip is not relaunched and is offered again when the lane commits", ctx do
    %{tree: tree} = live(ctx)
    report(ctx, "one", ["work"])

    out =
      "conflicted, for one agent: merge origin/main ...\n  #{git(~w(rev-parse HEAD), tree)}: one.txt\n"

    opts = opts(fn -> {out, 1} end)

    assert [{"one", "refused: " <> _}] = HandbackLand.check(ctx.root, ctx.reports, opts)
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    assert last(ctx, "one") == "work"
    refute_received {:launch, _}
    refute_received {:alert, _}

    git(~w(commit -q --allow-empty -m next), tree)
    assert [{"one", "refused: " <> _}] = HandbackLand.check(ctx.root, ctx.reports, opts)
  end

  @tag scenario: "coding-loop/FR-12414/S3"
  test "a working lane with no newly ticked task, or whose report ended, is not offered", ctx do
    live(ctx, " ")
    opts = opts(fn -> flunk("shipped") end)
    report(ctx, "one", ["work"])
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []

    git(~w(checkout -q --detach), Path.join(ctx.tmp_dir, "tree"))
    git(~w(worktree remove --force #{Path.join(ctx.tmp_dir, "tree")}), ctx.root)
    git(~w(checkout -q lane/one), ctx.root)
    File.write!(Path.join(ctx.root, "openspec/changes/c/tasks.md"), "- [x] 1.1 First.\n")
    git(~w(commit -q -a -m tick), ctx.root)
    report(ctx, "one", ["one-LAND-REFUSED red"])
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []

    git(~w(checkout -q main), ctx.root)
    report(ctx, "one", ["work"])
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
  end

  @tag scenario: "coding-loop/FR-12414/S4"
  test "the steward's own clone ships a lane only the loops' checkout holds", ctx do
    %{tip: tip} = live(ctx)
    git(~w(push -q origin :lane/one), ctx.root)
    clone = Path.join(ctx.tmp_dir, "steward")
    git(["clone", "-q", Path.join(ctx.tmp_dir, "origin.git"), clone], ctx.tmp_dir)
    report(ctx, "one", ["work"])
    ship = opts(fn -> {"landed: #{tip} at abc123\n", 0} end)

    assert HandbackLand.check(clone, ctx.reports, ship) == []
    held = [checkouts: [ctx.root]] ++ ship
    assert HandbackLand.check(clone, ctx.reports, held) == [{"one", "landed abc123"}]
    assert_received {:ship, [^tip]}
    assert git(["cat-file", "-t", tip], clone) == "commit"

    report(ctx, "one", ["one-DONE #{tip}"])
    assert HandbackLand.check(clone, ctx.reports, held) == [{"one", "one-LANDED abc123"}]
    assert_received {:ship, [^tip]}
  end

  # A finished lane `done` beside the working lane `one`.
  defp two(ctx) do
    %{tip: tip} = live(ctx)
    git(~w(push -q origin lane/one~1:refs/heads/lane/done), ctx.root)
    report(ctx, "one", ["work"])
    report(ctx, "done", ["done-DONE #{ctx.tip}"])
    tip
  end

  @tag scenario: "coding-loop/FR-12438/S1"
  test "one landing takes the finished and the working lanes, and one of them may stay out",
       ctx do
    tip = two(ctx)

    out = """
    MERGED lane/done
    CONFLICT #{tip}: one.txt, a.txt
    batch: 1 merged, 1 skipped
    landed 1111111..abc123 on origin/main
    """

    assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, 9} end)) == [
             {"done", "done-LANDED abc123"},
             {"one", "refused: conflicts with main in one.txt, a.txt"}
           ]

    assert_received {:ship, ["lane/done", ^tip]}
    refute_received {:ship, _}
    assert last(ctx, "done") == "done-LANDED abc123"
    assert File.read!(Path.join(ctx.reports, "one.offered")) =~ "#{tip} refused: conflicts"
  end

  @tag scenario: "coding-loop/FR-12438/S1"
  test "a branch red alone is refused, and one merged by a landing that was not pushed is too",
       ctx do
    tip = two(ctx)
    out = "MERGED lane/done\nRED #{tip}: compile: warnings\ntests: red over 3 files\n"

    assert [{"done", "done-LAND-REFUSED " <> why}, {"one", "refused: compile: warnings"}] =
             HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, 1} end))

    assert why =~ "tests: red over 3 files"
  end

  @tag scenario: "coding-loop/FR-12438/S2"
  test "a busy host or another landing refuses no lane, and the next pass lands both", ctx do
    tip = two(ctx)

    seat =
      "lagrange-lane-gate: lagrange-runs.slice has 900 MB, under the 6144 MB of demo; the host is busy"

    for {out, status} <- [
          {seat, 75},
          {"MERGED lane/done\nRED #{tip}: compile: #{seat}\n", 1},
          {"", 4}
        ] do
      assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, status} end)) == []
      assert last(ctx, "done") == "done-DONE #{ctx.tip}"
      refute File.exists?(Path.join(ctx.reports, "one.offered"))
      refute_received {:alert, _}
    end

    out = "MERGED lane/done\nMERGED #{tip}\nlanded 1111111..abc123 on origin/main\n"

    assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, 0} end)) == [
             {"done", "done-LANDED abc123"},
             {"one", "landed abc123"}
           ]
  end

  # Three done lanes whose landing goes red, naming none, when it holds `culprit`.
  defp red_with(ctx, culprit) do
    for name <- ~w(three two) do
      git(~w(push -q origin lane/one:lane/#{name}), ctx.root)
      report(ctx, name, ["#{name}-DONE #{ctx.tip}"])
    end

    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    me = self()

    ship = fn _root, refs ->
      send(me, {:ship, refs})

      if culprit in refs,
        do: {Enum.map_join(refs, &"MERGED #{&1}\n") <> "deps: red\n", 1},
        else: {Enum.map_join(refs, &"landed: #{&1} at abc123\n"), 0}
    end

    Keyword.put(opts(fn -> flunk("unused") end), :ship, ship)
  end

  @tag scenario: "coding-loop/FR-12464/S1"
  test "a red that names no lane refuses only its culprit, half as many lanes a pass", ctx do
    opts = red_with(ctx, "lane/three")
    pass = fn -> HandbackLand.check(ctx.root, ctx.reports, opts) end

    assert pass.() == []
    assert_received {:ship, ["lane/one", "lane/three", "lane/two"]}
    refute_received {:alert, _}

    assert pass.() == []
    assert_received {:ship, ["lane/one", "lane/three"]}

    assert [{"one", "one-LANDED abc123"}] = pass.()
    assert_received {:ship, ["lane/one"]}

    assert pass.() == []
    assert_received {:ship, ["lane/three", "lane/two"]}

    assert [{"three", "three-LAND-REFUSED " <> why}] = pass.()
    assert_received {:ship, ["lane/three"]}
    assert why =~ "deps: red"
    assert_received {:alert, %{key: "lane_land:three"}}

    assert pass.() == [{"two", "two-LANDED abc123"}]
    assert_received {:ship, ["lane/two"]}
    refute_received {:alert, _}
  end

  @tag scenario: "coding-loop/FR-12464/S2"
  test "a busy host keeps the narrowed batch for the next pass", ctx do
    opts = red_with(ctx, "lane/three")
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    assert_received {:ship, [_, _, _]}

    busy = Keyword.put(opts, :ship, fn _, _ -> {"", 75} end)
    assert HandbackLand.check(ctx.root, ctx.reports, busy) == []

    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    assert_received {:ship, ["lane/one", "lane/three"]}
  end

  @tag scenario: "coding-loop/FR-12461/S1"
  test "the whole output of the last landing stays in one bounded file", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    out = String.duplicate("a line of the compile\n", 20_000) <> "the cause\nx\ny\nz\n"
    opts = opts(fn -> {out, 1} end)

    assert [{"one", "one-LAND-REFUSED " <> _}] = HandbackLand.check(ctx.root, ctx.reports, opts)
    log = Path.join(ctx.reports, "last-landing-repo.log")
    assert_received {:alert, %{key: "lane_land:one", data: %{"log" => ^log}}}

    text = File.read!(log)
    assert text =~ ~r/\A\S+Z one: exit 1\n/
    assert String.ends_with?(text, "the cause\nx\ny\nz\n")
    assert byte_size(text) in 262_144..262_300
    assert Bitwise.band(File.stat!(log).mode, 0o777) == 0o644
  end

  @tag scenario: "coding-loop/FR-12461/S2"
  test "lanes left for later over an hour are asked about until they land", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    at = ~U[2026-12-30 10:00:00Z]
    busy = opts(fn -> {"lane gate: the host is busy\n", 75} end)
    pass = &HandbackLand.check(ctx.root, ctx.reports, [now: DateTime.add(at, &1, :minute)] ++ &2)

    assert pass.(0, busy) == []
    assert pass.(60, busy) == []
    refute_received {:alert, _}

    assert pass.(61, busy) == []
    assert_received {:alert, %{key: "lane_land_later", addressee: "orchestrator"} = item}
    assert item.reason =~ "the landing of one was left for later for 61 min"
    assert item.reason =~ "the host is busy; see #{ctx.reports}/last-landing-repo.log"
    refute_received {:close, _}

    assert [{"one", "one-LANDED 1"}] =
             pass.(70, opts(fn -> {"landed: lane/one at 1\n", 0} end))

    assert_received {:close, "lane_land_later"}
    assert pass.(80, busy) == []
    refute_received {:close, _}
  end

  @tag scenario: "coding-loop/FR-12438/S3"
  test "a product lands in a worktree of its own by the platform's command", ctx do
    head = git(~w(rev-parse HEAD), ctx.root)
    mix = Path.join(ctx.tmp_dir, "mix")

    File.write!(
      mix,
      "#!/bin/sh\npwd -P; git rev-parse HEAD; echo \"$@\"; git checkout -q lane/one\n"
    )

    File.chmod!(mix, 0o755)
    {out, 0} = HandbackLand.ship(ctx.root, ["lane/one", ctx.tip], mix)

    assert [dir, ^head, "gatehouse.hotfix.land --remote origin lane/one " <> _] =
             String.split(out, "\n", trim: true)

    refute File.exists?(dir)
    assert git(~w(worktree list), ctx.root) |> String.split("\n") |> length() == 1
    assert git(~w(rev-parse HEAD), ctx.root) == head

    File.mkdir_p!(Path.join(ctx.root, "ops/lib"))
    File.write!(Path.join(ctx.root, "ops/lib/ship.ex"), "")
    {out, 0} = HandbackLand.ship(ctx.root, ["lane/one"], mix)
    assert out =~ "lagrange.ship lane/one"
  end

  @tag scenario: "coding-loop/FR-12438/S3"
  test "a landing makes its missing worktree, and one that lost it or got none says so and refuses no lane",
       ctx do
    tree = Path.join(ctx.tmp_dir, "repo-wt/land")
    mix = Path.join(ctx.tmp_dir, "mix")
    File.write!(mix, "#!/bin/sh\nrm -rf #{tree}\necho '** (File.Error)'\nexit 1\n")
    File.chmod!(mix, 0o755)

    File.rm_rf!(Path.dirname(tree))
    assert {out, 75} = HandbackLand.ship(ctx.root, ["lane/one"], mix)
    assert out =~ "worktree #{tree} was removed while it ran; run this again\n** (File.Error)"

    git(~w(update-ref -d refs/remotes/origin/main), ctx.root)
    assert {out, 75} = HandbackLand.ship(ctx.root, ["lane/one"], mix)
    assert out =~ "the worktree #{tree} was not made"
  end

  # The lock names process 1, which lives and belongs to another account.
  @tag scenario: "coding-loop/FR-12474/S3"
  test "a landing of another account keeps its lock and its worktree", ctx do
    tree = Path.join(ctx.tmp_dir, "repo-wt/land")
    File.mkdir_p!(tree)
    File.write!(tree <> ".lock", "1")

    assert {out, 4} = HandbackLand.ship(ctx.root, ["lane/one"], "false")
    assert out =~ "another landing"
    assert File.dir?(tree)
  end

  @tag scenario: "coding-loop/FR-12438/S3"
  test "an account without a git name lands under the steward's, and a name of its own stays",
       ctx do
    mix = Path.join(ctx.tmp_dir, "mix")

    File.write!(
      mix,
      "#!/bin/sh\ngit commit -q --allow-empty -m x; git log -1 --format='%an %cn'\n"
    )

    File.chmod!(mix, 0o755)
    refs = ["lane/one"]

    git(["config", "user.name", "own"], ctx.root)
    git(["config", "user.email", "own@localhost"], ctx.root)
    assert {"own own\n", 0} = HandbackLand.ship(ctx.root, refs, mix)

    # An empty name is what git finds for a system account with no real name.
    git(["config", "user.name", ""], ctx.root)
    assert {"lagrange-steward lagrange-steward\n", 0} = HandbackLand.ship(ctx.root, refs, mix)
  end

  test "a done lane is shipped once and its report says it landed", ctx do
    report(ctx, "one", ["work", "one-DONE #{ctx.tip}"])
    opts = opts(fn -> {"landed: lane/one at abc123\n", 0} end)

    assert [{"one", "one-LANDED abc123"}] = HandbackLand.check(ctx.root, ctx.reports, opts)
    assert_received {:ship, ["lane/one"]}
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    refute_received {:ship, _}
  end

  test "a report that is not done, or names no lane of origin, is left alone", ctx do
    report(ctx, "one", ["work"])
    report(ctx, "two", ["two-DONE #{ctx.tip}"])

    assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> flunk("shipped") end)) == []
  end

  test "a failed lane of another repository is left to that repository", ctx do
    report(ctx, "theirs", ["theirs-FAILED no room"])

    assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {"", 0} end)) == []
    assert last(ctx, "theirs") == "theirs-FAILED no room"
    refute_received {:alert, _}
  end

  test "a report the account cannot read or write stops no other hand-back", ctx do
    report(ctx, "locked", ["locked-DONE abc1234"])
    File.chmod!(Path.join(ctx.reports, "locked.report"), 0)
    report(ctx, "readable", ["readable-DONE #{ctx.tip}"])
    File.chmod!(Path.join(ctx.reports, "readable.report"), 0o444)
    git(~w(push -q origin lane/one:lane/readable), ctx.root)
    report(ctx, "one", ["one-DONE #{ctx.tip}"])

    assert [{"one", _}] =
             HandbackLand.check(
               ctx.root,
               ctx.reports,
               opts(fn -> {"landed: lane/one at 1\n", 0} end)
             )
  end

  test "a failed report opens one orchestrator item, once", ctx do
    report(ctx, "one", ["one-FAILED gate red"])
    opts = opts(fn -> flunk("shipped") end)

    assert [{"one", "one-FAILED-SEEN"}] = HandbackLand.check(ctx.root, ctx.reports, opts)
    assert_received {:alert, %{key: "lane_failed:one", reason: reason}}
    assert reason =~ "gate red"
    assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
    refute_received {:alert, _}
  end

  test "a lane main already holds is marked landed without a ship", ctx do
    git(~w(merge -q --ff-only lane/one), ctx.root)
    git(~w(push -q origin main), ctx.root)
    report(ctx, "one", ["one-DONE #{ctx.tip}"])

    assert [{"one", "one-LANDED " <> _}] =
             HandbackLand.check(ctx.root, ctx.reports, opts(fn -> flunk("shipped") end))
  end

  test "a conflict relaunches the lane once with a merge pass, the second goes to the orchestrator",
       ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    File.write!(Path.join(ctx.reports, "one.task"), "Task.\n")
    out = "conflicted, for one agent: merge origin/main ...\n  lane/one: one.txt, a.txt\n"
    opts = opts(fn -> {out, 1} end)

    assert [{"one", "one-RELAUNCHED pass 2"}] = HandbackLand.check(ctx.root, ctx.reports, opts)
    assert_received {:launch, "one"}
    task = File.read!(Path.join(ctx.reports, "one.task"))
    assert task =~ "## Pass 2: merge origin/main, resolve, push"
    assert task =~ "one.txt, a.txt"

    File.write!(Path.join(ctx.reports, "one.report"), "one-DONE #{ctx.tip}\n", [:append])

    assert [{"one", "one-LAND-REFUSED " <> why}] =
             HandbackLand.check(ctx.root, ctx.reports, opts)

    assert why =~ "again after pass 2"
    refute_received {:launch, _}
    assert_received {:alert, %{key: "lane_land:one", addressee: "orchestrator"}}
  end

  test "a red ship or a failed relaunch opens one orchestrator item", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    red = opts(fn -> {"red: lane/one\n  compile failed\n", 1} end)

    assert [{"one", "one-LAND-REFUSED " <> _}] = HandbackLand.check(ctx.root, ctx.reports, red)
    assert_received {:alert, %{key: "lane_land:one"}}

    report(ctx, "one", ["one-DONE #{ctx.tip}"])

    failed =
      opts(fn -> {"conflicted, for one agent\n  lane/one: a.txt\n", 1} end, fn _, _, _ ->
        {:error, "one.launch names no launch"}
      end)

    assert [{"one", "one-LAND-REFUSED " <> why}] =
             HandbackLand.check(ctx.root, ctx.reports, failed)

    assert why =~ "one.launch names no launch"
    assert last(ctx, "one") =~ "one-LAND-REFUSED"
  end

  describe "coding-loop/FR-12474" do
    @tag scenario: "coding-loop/FR-12474/S1"
    test "the pass answers a failed lane and ships nothing, the landing ships and leaves it",
         ctx do
      report(ctx, "one", ["one-DONE #{ctx.tip}"])
      git(~w(push -q origin lane/one:lane/two), ctx.root)
      report(ctx, "two", ["two-FAILED gate red"])
      pass = [land: false] ++ opts(fn -> flunk("shipped") end)
      landing = [land: true] ++ opts(fn -> {"landed: lane/one at abc123\n", 0} end)

      assert HandbackLand.check(ctx.root, ctx.reports, landing) == [{"one", "one-LANDED abc123"}]
      assert last(ctx, "two") == "two-FAILED gate red"

      report(ctx, "one", ["one-DONE #{ctx.tip}"])
      assert HandbackLand.check(ctx.root, ctx.reports, pass) == [{"two", "two-FAILED-SEEN"}]
      assert last(ctx, "one") == "one-DONE #{ctx.tip}"
    end

    @tag scenario: "coding-loop/FR-12474/S2"
    test "a lane handed back again while its older commit landed is left for the next landing",
         ctx do
      report(ctx, "one", ["one-DONE #{ctx.tip}"])
      again = "one-DONE " <> String.duplicate("a", 40)

      opts =
        opts(fn ->
          File.write!(Path.join(ctx.reports, "one.report"), again <> "\n", [:append])
          {"landed: lane/one at abc123\n", 0}
        end)

      assert HandbackLand.check(ctx.root, ctx.reports, opts) == []
      assert last(ctx, "one") == again
    end

    @tag scenario: "coding-loop/FR-12474/S3"
    test "a second landing of the repository starts nothing while one runs", ctx do
      mix = Path.join(ctx.tmp_dir, "mix")

      File.write!(
        mix,
        "#!/bin/sh\ntouch started\nwhile [ ! -e #{ctx.tmp_dir}/go ]; do sleep 0.1; done\n"
      )

      File.chmod!(mix, 0o755)
      refute HandbackLand.landing?(ctx.root)
      first = Task.async(fn -> HandbackLand.ship(ctx.root, ["lane/one"], mix) end)
      tree = Path.join(ctx.tmp_dir, "repo-wt/land")
      LagrangeTestKit.Within.until(fn -> File.exists?(Path.join(tree, "started")) end)

      assert {out, 4} = HandbackLand.ship(ctx.root, ["lane/one"], mix)
      assert out =~ "another landing"
      assert HandbackLand.landing?(ctx.root)
      assert File.exists?(Path.join(tree, "started"))

      File.write!(Path.join(ctx.tmp_dir, "go"), "")
      assert {_, 0} = Task.await(first)
      refute HandbackLand.landing?(ctx.root)
    end
  end

  @tag scenario: "coding-loop/FR-12476/S1"
  test "a red named after a wait for room refuses that lane", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])

    out =
      "the host is busy; the run waits for room\nMERGED lane/one\nRED lane/one: compile: undefined function x/0\n"

    assert [{"one", "one-LAND-REFUSED " <> why}] =
             HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, 21} end))

    assert why =~ "undefined function x/0"
  end

  @tag scenario: "coding-loop/FR-12476/S2"
  test "a red whose own lines say the host was busy refuses no lane", ctx do
    report(ctx, "one", ["one-DONE #{ctx.tip}"])
    out = "red: lane/one\n  mix compile\n  waited 3600 s for room here; stopped\n"
    assert HandbackLand.check(ctx.root, ctx.reports, opts(fn -> {out, 1} end)) == []
    assert last(ctx, "one") == "one-DONE #{ctx.tip}"
  end

  describe "coding-loop/FR-12475" do
    setup ctx do
      out = "conflicted, for one agent\n  lane/one: a.txt\n"
      report(ctx, "one", ["one-DONE #{ctx.tip}"])
      stub = Path.join(ctx.tmp_dir, "laneq")

      File.write!(
        stub,
        "#!/bin/sh\necho \"${PWD##*/} $*\" >> #{ctx.tmp_dir}/started\nexit ${STUB_EXIT:-0}\n"
      )

      File.chmod!(stub, 0o755)
      %{stub: stub, opts: Keyword.delete(opts(fn -> {out, 1} end), :launch)}
    end

    @tag scenario: "coding-loop/FR-12475/S1"
    test "the command of the host starts a lane with no launch file, its name last", ctx do
      opts = [lane_launch: [ctx.stub, "--model", "a b"]] ++ ctx.opts
      assert [{"one", "one-RELAUNCHED pass 2"}] = HandbackLand.check(ctx.root, ctx.reports, opts)
      assert File.read!(Path.join(ctx.tmp_dir, "started")) == "repo --model a b one\n"
      refute_received {:alert, _}
    end

    @tag scenario: "coding-loop/FR-12475/S2"
    test "a program that is missing, and no command at all, open one item naming the lane", ctx do
      for {command, says} <- [
            {["/no/such/program"], "/no/such/program"},
            {nil, "one.launch names no launch"}
          ] do
        report(ctx, "one", ["one-DONE #{ctx.tip}"])
        opts = [lane_launch: command] ++ ctx.opts

        assert [{"one", "one-LAND-REFUSED " <> why}] =
                 HandbackLand.check(ctx.root, ctx.reports, opts)

        assert why =~ says
        assert_received {:alert, %{key: "lane_land:one"}}
        refute_received {:alert, _}
      end
    end
  end
end
