defmodule Lagrange.Loop.StewardCutLaneTest do
  # protects: coding-loop/FR-12472 the steward starts a lane whose agent ended on a lost connection or an API error once
  # per cut in the worktree it had, only while the model answers, and gives up after two starts in six hours with one item
  # guards: Lagrange.Loop.Steward.HandbackLand
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Steward.HandbackLand

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @now ~U[2026-12-30 14:00:00Z]
  @at DateTime.to_unix(@now) - 600
  @git_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@t"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@t"}
  ]
  @cut %{
    "type" => "result",
    "subtype" => "success",
    "is_error" => true,
    "terminal_reason" => "api_error",
    "api_error_status" => nil,
    "result" => "API Error: Connection dropped (ECONNRESET). Check the proxy set in HTTPS_PROXY."
  }

  defp git(args, cd) do
    {out, 0} = System.cmd("git", args, cd: cd, stderr_to_stdout: true, env: @git_env)
    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    File.mkdir_p!(Path.join(dir, "lanes"))
    git(~w(init -q --bare --initial-branch=main #{origin}), dir)
    git(~w(init -q --initial-branch=main #{root}), dir)
    git(["remote", "add", "origin", origin], root)
    git(~w(commit -q --allow-empty -m base), root)
    git(~w(push -q origin main), root)
    %{root: root, reports: Path.join(dir, "lanes")}
  end

  defp lane(ctx, name, report \\ "") do
    tree = Path.join(ctx.tmp_dir, name)
    git(["worktree", "add", "-q", "-b", "lane/" <> name, tree, "main"], ctx.root)
    File.write!(Path.join(tree, "work.txt"), "half done\n")
    File.write!(Path.join(ctx.reports, name <> ".report"), report)
    File.write!(Path.join(ctx.reports, name <> ".task"), "The brief of #{name}.\n")
    tree
  end

  # The agent's own record of the lane, ended at `at` by `last`.
  defp ends(ctx, name, last \\ @cut, at \\ @at) do
    path = Path.join(ctx.reports, name <> ".jsonl")
    init = %{"type" => "system", "subtype" => "init"}
    File.write!(path, Enum.map([init, last], &[JSON.encode!(&1), "\n"]))
    File.touch!(path, at)
  end

  defp pass(ctx, opts \\ []) do
    me = self()

    HandbackLand.check(ctx.root, ctx.reports,
      now: @now,
      ship: fn _root, _refs -> {"", 4} end,
      egress: fn ->
        send(me, :asked)
        Keyword.get(opts, :egress, :ok)
      end,
      launch: fn _root, dir, name ->
        send(me, {:launch, name, File.read!(Path.join(dir, name <> ".report"))})
        Keyword.get(opts, :launch, :ok)
      end,
      alert: fn attrs -> send(me, {:alert, attrs}) end,
      close: fn key -> send(me, {:close, key}) end
    )
  end

  defp read(ctx, file), do: File.read!(Path.join(ctx.reports, file))

  @tag scenario: "coding-loop/FR-12472/S1"
  test "S1 a cut lane goes on in its worktree, once per cut", ctx do
    tree = lane(ctx, "one", "work\n")
    ends(ctx, "one")

    marker = "one-RELAUNCHED cut #{@at}"
    assert pass(ctx) == [{"one", marker}]
    assert_received {:launch, "one", report}
    assert report == "work\n#{marker}\n"
    assert File.read!(Path.join(tree, "work.txt")) == "half done\n"
    refute_received {:alert, _}

    task = read(ctx, "one.task")
    assert task =~ "The brief of one.\n"
    assert task =~ "Connection dropped (ECONNRESET)"
    assert task =~ "one-DONE"

    assert pass(ctx) == []
    refute_received {:launch, _, _}

    ends(ctx, "one", %{@cut | "api_error_status" => 529}, @at + 60)
    assert pass(ctx) == [{"one", "one-RELAUNCHED cut #{@at + 60}"}]
    assert_received {:launch, "one", _}
  end

  @tag scenario: "coding-loop/FR-12472/S2"
  test "S2 while the model does not answer no start is spent and one item names the lanes", ctx do
    for name <- ~w(one two) do
      lane(ctx, name)
      ends(ctx, name)
    end

    dead = [egress: {:error, "no egress to the agent's API: HTTP 000"}]

    for _ <- 1..3 do
      assert pass(ctx, dead) == []
      assert_received :asked
      refute_received :asked
      assert_received {:alert, %{key: "lanes_cut", addressee: "orchestrator", reason: why}}
      assert why =~ "one, two"
      assert why =~ "HTTP 000"
      refute_received {:launch, _, _}
    end

    assert read(ctx, "one.report") == ""

    assert [{"one", _}, {"two", _}] = pass(ctx)
    assert_received {:close, "lanes_cut"}
  end

  @tag scenario: "coding-loop/FR-12472/S3"
  test "S3 a third cut or kill in six hours is one item and no start", ctx do
    before = "one-RELAUNCHED killed #{@at - 21_000}\none-RELAUNCHED cut #{@at - 60}\n"
    lane(ctx, "one", before)
    ends(ctx, "one")

    assert [{"one", "one-FAILED-SEEN cut " <> _}] = pass(ctx)
    refute_received {:launch, _, _}
    assert_received {:alert, %{key: "lane_cut:one", addressee: "orchestrator", reason: why}}
    assert why =~ "twice"
    assert why =~ "ECONNRESET"

    assert pass(ctx) == []
    refute_received {:alert, _}
  end

  @tag scenario: "coding-loop/FR-12472/S3"
  test "S3 a lane whose task file is closed to the steward is one item, and the next lane starts",
       ctx do
    for name <- ~w(one two) do
      lane(ctx, name)
      ends(ctx, name)
    end

    File.chmod!(Path.join(ctx.reports, "one.task"), 0o444)

    assert [{"one", "one-FAILED-SEEN cut " <> _}, {"two", "two-RELAUNCHED cut " <> _}] = pass(ctx)
    assert_received {:alert, %{key: "lane_cut:one", reason: why}}
    assert why =~ "one.task"
    assert_received {:launch, "two", _}
    refute_received {:launch, "one", _}
  end

  @tag scenario: "coding-loop/FR-12472/S4"
  test "S4 a lane that ended, works or is long gone is left alone, and the model is not asked",
       ctx do
    for {name, report} <- [{"ready", "ready-READY abc1234\n"}, {"done", "done-LANDED abc1234\n"}] do
      lane(ctx, name, report)
      ends(ctx, name)
    end

    for name <- ~w(finished working fresh old), do: lane(ctx, name)
    ends(ctx, "finished", %{"type" => "result", "is_error" => false, "result" => "done"})
    ends(ctx, "working", %{"type" => "assistant", "message" => %{"content" => []}})
    ends(ctx, "fresh", @cut, @at + 570)
    ends(ctx, "old", @cut, @at - 90_000)
    ends(ctx, "theirs")

    assert pass(ctx) == []
    refute_received :asked
    refute_received {:launch, _, _}
    refute_received {:alert, _}
  end
end
