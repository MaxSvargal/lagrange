defmodule Lagrange.Loop.StewardKilledLaneTest do
  # protects: coding-loop/FR-12441 the steward starts a lane its host killed once per kill in the worktree it had, gives
  # up after two starts in six hours with one item, and leaves every lane that ended by itself or is not its own
  # guards: Lagrange.Loop.Steward.HandbackLand
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Steward.HandbackLand

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @at 1_798_603_822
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
    for name <- ~w(lanes units), do: File.mkdir_p!(Path.join(dir, name))
    git(~w(init -q --bare --initial-branch=main #{origin}), dir)
    git(~w(init -q --initial-branch=main #{root}), dir)
    git(["remote", "add", "origin", origin], root)
    git(~w(commit -q --allow-empty -m base), root)
    git(~w(push -q origin main), root)
    %{root: root, reports: Path.join(dir, "lanes"), units: Path.join(dir, "units")}
  end

  # A lane at work in a worktree that holds uncommitted work, its report as `lines`.
  defp lane(ctx, name, lines) do
    tree = Path.join(ctx.tmp_dir, name)
    git(["worktree", "add", "-q", "-b", "lane/" <> name, tree, "main"], ctx.root)
    File.write!(Path.join(tree, "work.txt"), "half done\n")
    File.write!(Path.join(ctx.reports, name <> ".report"), Enum.map(lines, &(&1 <> "\n")))
    File.write!(Path.join(ctx.reports, name <> ".task"), "The brief of #{name}.\n")
    tree
  end

  defp ends(ctx, kills) do
    lines = for {name, at, why} <- kills, do: "lane-#{name}.service #{at} #{why}\n"
    File.write!(Path.join(ctx.units, "lanes-dev1.txt"), lines)
  end

  defp oom(name, at), do: {name, at, "Failed with result 'oom-kill'."}

  defp pass(ctx, launch \\ :ok) do
    me = self()

    HandbackLand.check(ctx.root, ctx.reports,
      units: ctx.units,
      ship: fn _root, _refs -> {"", 4} end,
      launch: fn _root, dir, name ->
        send(me, {:launch, name, File.read!(Path.join(dir, name <> ".report"))})
        launch
      end,
      alert: fn attrs -> send(me, {:alert, attrs}) end
    )
  end

  defp read(ctx, file), do: File.read!(Path.join(ctx.reports, file))

  @tag scenario: "coding-loop/FR-12441/S1"
  test "S1 a killed lane is started once per kill and keeps its worktree", ctx do
    tree = lane(ctx, "one", ["work"])
    ends(ctx, [oom("one", @at)])

    marker = "one-RELAUNCHED killed #{@at}"
    assert pass(ctx) == [{"one", marker}]
    # The marker stands before the start, so a pass that dies in it does not start the lane twice.
    assert_received {:launch, "one", report}
    assert report == "work\n#{marker}\n"
    assert File.read!(Path.join(tree, "work.txt")) == "half done\n"

    task = read(ctx, "one.task")
    assert task =~ "The brief of one.\n"
    assert task =~ "Failed with result 'oom-kill'"
    assert task =~ "one-DONE"

    assert pass(ctx) == []
    refute_received {:launch, _, _}

    ends(ctx, [{"one", @at + 60, "Failed with result 'signal'."}])
    assert pass(ctx) == [{"one", "one-RELAUNCHED killed #{@at + 60}"}]
    assert_received {:launch, "one", _}
    refute_received {:alert, _}
  end

  @tag scenario: "coding-loop/FR-12441/S1"
  test "S1 a storm is started four lanes a pass, the oldest kill first", ctx do
    names = for n <- 1..5, do: "l#{n}"
    for name <- names, do: lane(ctx, name, [])
    ends(ctx, for({name, n} <- Enum.with_index(names), do: oom(name, @at - n)))

    assert Enum.map(pass(ctx), &elem(&1, 0)) == ~w(l5 l4 l3 l2)
    assert Enum.map(pass(ctx), &elem(&1, 0)) == ["l1"]
  end

  @tag scenario: "coding-loop/FR-12441/S2"
  test "S2 a third kill in six hours is one item and no start", ctx do
    lane(ctx, "one", for(at <- [@at - 21_000, @at - 60], do: "one-RELAUNCHED killed #{at}"))
    ends(ctx, [oom("one", @at)])

    assert [{"one", "one-FAILED-SEEN killed " <> _}] = pass(ctx)
    refute_received {:launch, _, _}
    assert_received {:alert, %{key: "lane_killed:one", addressee: "orchestrator", reason: why}}
    assert why =~ "twice"

    assert pass(ctx) == []
    refute_received {:alert, _}
  end

  @tag scenario: "coding-loop/FR-12441/S2"
  test "S2 a start over six hours old does not count, and a start that fails is one item", ctx do
    lane(ctx, "one", for(at <- [@at - 21_700, @at - 60], do: "one-RELAUNCHED killed #{at}"))
    ends(ctx, [oom("one", @at)])

    assert [{"one", "one-FAILED-SEEN killed " <> _}] = pass(ctx, {:error, "no launch"})
    assert_received {:launch, "one", _}
    assert_received {:alert, %{key: "lane_killed:one", reason: why}}
    assert why =~ "no launch"
    assert pass(ctx) == []
  end

  @tag scenario: "coding-loop/FR-12441/S3"
  test "S3 a lane that ended, failed by itself or is not ours is left alone", ctx do
    lane(ctx, "ready", ["ready-READY abc1234"])
    lane(ctx, "done", ["done-DONE abc1234"])
    lane(ctx, "failed", ["failed-FAILED-SEEN"])
    lane(ctx, "exited", ["work"])
    File.write!(Path.join(ctx.reports, "theirs.report"), "work\n")

    ends(
      ctx,
      for(name <- ~w(ready done failed theirs), do: oom(name, @at)) ++
        [{"exited", @at, "Failed with result 'exit-code'."}]
    )

    assert pass(ctx) == []
    refute_received {:launch, _, _}
    refute_received {:alert, _}
  end
end
