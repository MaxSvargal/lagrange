# protects: coding-loop/FR-10455 a repair-main review reads the diff from the red main commit to the branch, not from the loop's start point
defmodule Lagrange.Loop.MainRepairReviewTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.MainRepair

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"

  @tag scenario: "coding-loop/FR-10455/S1"
  test "the review of a repair started past a stale green names only the repair's files",
       %{dir: dir} do
    root = repo!(dir, %{}, config: @config)
    before = git!(root, ["rev-parse", "main"])
    write!(root, "lib/landed_after_green.ex", "landed")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "A landing after green"])
    red = git!(root, ["rev-parse", "main"])
    change = "repair-main-#{String.slice(red, 0, 9)}-1"

    opened = open!(root, change)
    git!(root, ["switch", "-q", "--detach", before])
    open!(root, change)
    git!(root, ["update-ref", "refs/remotes/origin/green", "HEAD"])
    git!(root, ["switch", "-q", "main"])
    git!(root, ["branch", "repair/" <> change, opened])
    assert MainRepair.red_base(root, change) == red

    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, _outcome, _loop}, _} =
      run_loop(root, [change], [%{write: %{"lib/fix.ex" => "fixed"}}],
        review: review,
        from: %{change => "repair/" <> change}
      )

    [request] = ScriptedAgent.requests(review)
    assert request.prompt =~ "lib/fix.ex"
    refute request.prompt =~ "lib/landed_after_green.ex"
  end

  # Commits the approved change `change` on the checkout's HEAD; its sha.
  defp open!(root, change) do
    dir = "openspec/changes/" <> change
    write!(root, dir <> "/tasks.md", tasks(["1.1 Edit `lib/fix.ex` {tokens: 1000}"]))

    write!(
      root,
      dir <> "/proposal.md",
      "## Why\n\nMain is red.\n\n## What Changes\n\n- Fix it.\n"
    )

    write!(root, dir <> "/design.md", "# Design\n")
    write!(root, dir <> "/contract.yaml", contract_of([]))

    write!(
      root,
      dir <> "/.openspec.yaml",
      "schema: lagrange\nblast_radius: coupled\nstatus: approved\n"
    )

    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Open #{change} to repair a red main"])
    git!(root, ["rev-parse", "HEAD"])
  end

  test "another change has no red base", %{dir: dir} do
    root = repo!(dir, %{})
    assert MainRepair.red_base(root, "c") == nil
    assert MainRepair.red_base(root, "repair-main-0000000ff-1") == nil
  end
end
