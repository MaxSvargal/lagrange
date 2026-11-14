defmodule Lagrange.Loop.StewardIdentityTest do
  # protects: coding-loop/FR-366 the steward never lands, approves or
  # deploys work it wrote: a lane any of whose commits carries
  # `Acted-By: steward`, or a branch a session it started made, is escalated
  # for the orchestrator or person instead.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward
  alias Lagrange.Loop.Steward.{Audit, Digest}

  @land [
    id: "land-product",
    action: :land,
    repo: "product",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  # A lane `branch` off main whose first commit carries the steward's mark
  # and whose last one does not.
  defp steward_lane!(ctx, branch) do
    git!(ctx.root, ["checkout", "-q", "-b", branch, "main"])
    write!(ctx.root, "lib/fix.ex", "defmodule Fix do\nend\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "fix the red step", "-m", "Acted-By: steward"])
    write!(ctx.root, "lib/fix_more.ex", "defmodule FixMore do\nend\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "follow-up by the session"])
    git!(ctx.root, ["checkout", "-q", "main"])
  end

  @tag scenario: "coding-loop/FR-366/S1"
  test "a green fix lane with one steward commit before the last is not landed and is listed",
       ctx do
    policy!(ctx, [@land])
    steward_lane!(ctx, "lane/fix")
    id = green_batch!(ctx, "prepush:fix:r1", ["lane/fix"])

    assert [{"land-product|" <> ^id, {:escalated, text}}] = pass(ctx)
    refute_received {:steward, :land, _}
    assert text =~ "lane/fix" and text =~ "Acted-By: steward"

    assert [%{"kind" => "own work", "trigger" => ^id, "text" => listed}] =
             Digest.entries(ctx.root, DateTime.utc_now())

    assert listed =~ "orchestrator or person"
    assert Audit.rows(ctx.log) == []
  end

  test "a branch a session the steward started is not landed, though no commit is marked",
       ctx do
    rerun = [
      id: "rerun-red",
      action: :rerun,
      repo: "product",
      trigger: [row: "classified"]
    ]

    policy!(ctx, [rerun, @land])
    row!(ctx, %{"row" => "classified", "id" => "classified:x:r1", "run" => "run-1"})

    started = {:ok, %{command: "fake rerun", result: "rerun started", started: ["lane/a"]}}
    assert [{_, "rerun started"}] = pass(ctx, replies: [rerun: started])
    assert Steward.state(ctx.state)["started"] == ["lane/a"]

    id = green_batch!(ctx, "prepush:a:r1", ["lane/a"])
    assert [{"land-product|" <> ^id, {:escalated, text}}] = pass(ctx)
    refute_received {:steward, :land, _}
    assert text =~ "lane/a" and text =~ "started"
  end

  test "a lane no steward wrote still lands", ctx do
    policy!(ctx, [@land])
    id = green_batch!(ctx, "prepush:a:r1", ["lane/a"])

    assert [{_, "land done"}] = pass(ctx)
    assert_received {:steward, :land, ^id}
  end

  test "a change one of whose commits the steward marked is not approved", ctx do
    approve = [id: "approve-docs", action: :approve, repo: "product", trigger: [row: "draft"]]
    policy!(ctx, [approve])

    write!(ctx.root, "openspec/changes/fix-docs/proposal.md", "# Fix docs\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "draft fix-docs", "-m", "Acted-By: steward"])
    write!(ctx.root, "openspec/changes/fix-docs/tasks.md", "## 1. Docs\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "tasks of fix-docs"])

    id = row!(ctx, %{"row" => "draft", "id" => "draft:fix-docs:r1", "change" => "fix-docs"})

    assert [{_, {:escalated, text}}] = pass(ctx)
    refute_received {:steward, :approve, ^id}
    assert text =~ "fix-docs"
  end
end
