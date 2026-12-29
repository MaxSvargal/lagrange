# protects: verification/FR-9126 a finished change no loop runs is archived by the steward
# guards: Lagrange.Loop.Steward.Backlog
defmodule Lagrange.Loop.StewardBacklogTest do
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase, only: [log_rows: 1, pass: 2]

  alias Lagrange.Loop.Steward.{Digest, Repository}
  alias Lagrange.Loop.Store.Loop

  @index "openspec/changes/archive/INDEX.tsv"
  @header "date\tchange\tlevel\tcapabilities\tadded\tmodified\tremoved\trenamed\twhy\n"
  @x "x/FR-#{400 + 64}"
  @y "x/FR-#{400 + 65}"
  @now ~U[2026-12-30 08:00:00Z]

  defp change(req, tasks \\ "- [x] 1.1 Edit `lib/app.ex`\n") do
    planned("status: approved\n", %{
      tasks: "## 1. Work\n\n" <> tasks,
      spec: """
      ## ADDED Requirements

      ### Requirement: `#{req}` - a level

      The app SHALL keep a level.

      #### Scenario: kept {##{req}/S1}
      - **WHEN** an item is saved
      - **THEN** its level is kept
      """
    })
  end

  defp keyed do
    """
    defmodule LevelTest do
      use ExUnit.Case

      @tag scenario: "#{@x}/S1"
      test "#{@x}/S1 the level is kept", do: assert(true)
    end
    """
  end

  defp ctx!(dir, changes) do
    root = repo!(dir, changes, files: %{@index => @header, "test/level_test.exs" => keyed()})
    policy = Path.join(dir, "steward.exs")
    name = Path.basename(root)
    File.write!(policy, inspect(allow: [], backlog: [name]))

    %{
      root: root,
      name: name,
      stream: Path.join(dir, "verdicts/stream.jsonl"),
      policy: policy,
      log: Path.join(dir, "steward/decisions.tsv"),
      state: Path.join(dir, "steward/state.json")
    }
  end

  defp run(ctx, opts \\ []) do
    ship = fn root, sha ->
      git!(root, ["merge", "-q", "--ff-only", sha])
      {"landed: #{sha} at #{sha}", 0}
    end

    pass(ctx, Keyword.merge([now: @now, ship: ship, notify: fn _ -> :ok end], opts))
  end

  defp open(ctx),
    do:
      for(id <- ~w(add-x add-y), File.dir?(Path.join([ctx.root, "openspec/changes", id])), do: id)

  defp listed(ctx), do: Enum.map_join(Digest.entries(ctx.root, @now), "\n", & &1["text"])

  @tag scenario: "verification/FR-9126/S1"
  test "verification/FR-9126/S1 a ticked change is archived, one with a reason is listed", %{
    dir: dir
  } do
    # The second change adds a requirement the first holds already.
    ctx = ctx!(dir, %{"add-x" => change(@x), "add-y" => change(@x)})
    before = git!(ctx.root, ["rev-parse", "HEAD"])

    assert {"backlog", "archived 1, 1 finished stay open"} in run(ctx)

    assert open(ctx) == ["add-y"]
    assert git!(ctx.root, ["log", "--format=%s", before <> "..HEAD"]) =~ ~r/\Aadd-x: archive\n?\z/
    assert listed(ctx) =~ ~r/add-y stays open: .*#{@x}/
    assert git!(ctx.root, ["worktree", "list"]) |> String.split("\n", trim: true) |> length() == 1
    assert log_rows(ctx) == []

    # Once a day: a second pass of the day takes nothing.
    refute List.keymember?(run(ctx), "backlog", 0)
  end

  test "a change a live loop runs and one with an open task stay open", %{dir: dir} do
    ctx =
      ctx!(dir, %{
        "add-x" => change(@x),
        "add-y" => change(@y, "- [ ] 1.1 Edit `lib/app.ex`\n")
      })

    Ash.create!(Loop, %{repo_root: ctx.root, changes: ["add-x"]}, action: :start)

    run(ctx)

    assert open(ctx) == ["add-x", "add-y"]
    assert listed(ctx) =~ "add-x stays open: a live loop runs it"
    refute listed(ctx) =~ "add-y"
  end

  # `coding-loop/FR-12414`: the steward looks for lanes in these checkouts.
  test "the checkouts of a repository's loops are named once, the newest loop's first" do
    for {root, at} <- Enum.with_index(~w(/a/shop /b/shop /a/shop /a/workshop)),
        do: Ash.create!(Loop, %{repo_root: root, changes: ["add-#{at}"]}, action: :start)

    assert Repository.loop_checkouts("shop") == ~w(/a/shop /b/shop)
  end

  test "a landing that fails leaves the change open and says why", %{dir: dir} do
    ctx = ctx!(dir, %{"add-x" => change(@x)})

    run(ctx, ship: fn _, _ -> {"does not compile", 1} end)

    assert open(ctx) == ["add-x"]
    assert listed(ctx) =~ "add-x stays open: the landing failed: does not compile"
  end
end
