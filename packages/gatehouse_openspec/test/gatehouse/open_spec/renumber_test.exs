defmodule Gatehouse.OpenSpec.RenumberTest do
  @moduledoc """
  The hand-back's trial merge renumbers a lane's draft ids the base has
  since taken (`verification/FR-1031`), in the change, the lane's tests and
  its contract draft, in one commit, and refuses an approved change's id.
  The fixture is a `main` base and a `lane` worktree; the checks are `true`,
  so only the renumbering is under test.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1031

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.Handback
  alias Gatehouse.OpenSpec.{Ids, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")

    put(
      main,
      "openspec/specs/fixture-lane/spec.md",
      requirement("fixture-lane/FR-199", "Hold the base")
    )

    put(main, "openspec/changes/.keep", "")
    put(main, ".gatehouse.exs", "[extensions: [Gatehouse.OpenSpec]]\n")
    git_init(main)
    commit(main, "base")

    lane = Path.join(dir, "lane")
    git(main, ["worktree", "add", "-q", "-b", "lane", lane])

    {:ok, main: main, lane: lane, dir: dir}
  end

  defp requirement(id, title) do
    "## ADDED Requirements\n\n### Requirement: `#{id}` - #{title}\n\nIt SHALL #{title}.\n\n" <>
      "#### Scenario: one {##{id}/S1}\n- **WHEN** it runs\n- **THEN** it holds\n"
  end

  @neighbors """
  fixture-lane/FR-200A
  fixture-lane/FR-200b
  fixture-a-fixture-lane/FR-200
  Xfixture-lane/FR-200
  9fixture-lane/FR-200
  """

  # The lane adds `fixture-lane/FR-200` in a draft change with a test and a
  # contract draft; the base adds the same id in another change.
  defp collide(ctx, status) do
    put(ctx.lane, "openspec/changes/lane-change/.openspec.yaml", "status: #{status}\n")

    put(
      ctx.lane,
      "openspec/changes/lane-change/specs/fixture-lane/spec.md",
      requirement("fixture-lane/FR-200", "Paint the lane")
    )

    put(
      ctx.lane,
      "openspec/changes/lane-change/tasks.md",
      "- [ ] 1.1 Test `fixture-lane/FR-200/S1`.\n"
    )

    put(
      ctx.lane,
      "openspec/changes/lane-change/proposed/contract.yaml",
      "requirements:\n  - id: fixture-lane/FR-200\n"
    )

    put(
      ctx.lane,
      "test/lane_test.exs",
      "# protects: fixture-lane/FR-200\n# not fixture-lane/FR-200a nor fixture-lane/FR-20\n"
    )

    # Ids that hold the moved one inside a longer id: none of them moves.
    put(ctx.lane, "test/neighbors.txt", @neighbors)

    commit(ctx.lane, "lane change")

    change(ctx.main, "base-change", %{
      "specs/fixture-lane/spec.md" => requirement("fixture-lane/FR-200", "Hold the base again")
    })

    commit(ctx.main, "base change")
  end

  defp read(root, path), do: File.read!(Path.join(root, path))

  defp head(root) do
    {out, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    String.trim(out)
  end

  defp changed(root, commit) do
    {out, 0} =
      System.cmd("git", ["show", "--name-only", "--format=", commit], cd: root)

    out |> String.split("\n", trim: true) |> Enum.sort()
  end

  @tag scenario: "verification/FR-1031/S1"
  test "verification/FR-1031/S1 a draft id taken on the base moves to the next free id in one commit",
       ctx do
    collide(ctx, "draft")
    before = head(ctx.lane)

    assert {:ok, _verdict} = Handback.run(ctx.lane, base: "main", command: ["true"])

    spec = read(ctx.lane, "openspec/changes/lane-change/specs/fixture-lane/spec.md")
    assert spec =~ "`fixture-lane/FR-201`"
    assert spec =~ "{#fixture-lane/FR-201/S1}"
    refute spec =~ "FR-200"
    assert read(ctx.lane, "openspec/changes/lane-change/tasks.md") =~ "`fixture-lane/FR-201/S1`"

    assert read(ctx.lane, "openspec/changes/lane-change/proposed/contract.yaml") =~
             "id: fixture-lane/FR-201\n"

    assert read(ctx.lane, "test/lane_test.exs") ==
             "# protects: fixture-lane/FR-201\n# not fixture-lane/FR-200a nor fixture-lane/FR-20\n"

    # One commit holds the move, on top of the lane's head.
    {parent, 0} = System.cmd("git", ["rev-parse", "HEAD~1"], cd: ctx.lane)
    assert String.trim(parent) == before

    assert changed(ctx.lane, "HEAD") == [
             "openspec/changes/lane-change/proposed/contract.yaml",
             "openspec/changes/lane-change/specs/fixture-lane/spec.md",
             "openspec/changes/lane-change/tasks.md",
             "test/lane_test.exs"
           ]

    # The merge of the renumbered lane holds no collision.
    probe = Path.join(ctx.dir, "probe")
    git(ctx.main, ["worktree", "add", "-q", "--detach", probe, "lane"])
    git(probe, ["merge", "-q", "--no-edit", "main"])
    assert probe |> Tree.load() |> Ids.collisions() == []
    git(ctx.main, ["worktree", "remove", "--force", probe])
  end

  test "an id inside a longer id or capability is left alone", ctx do
    collide(ctx, "draft")

    assert {:ok, _verdict} = Handback.run(ctx.lane, base: "main", command: ["true"])

    assert read(ctx.lane, "openspec/changes/lane-change/tasks.md") =~ "`fixture-lane/FR-201/S1`"
    assert read(ctx.lane, "test/neighbors.txt") == @neighbors
  end

  @tag scenario: "verification/FR-1031/S2"
  test "verification/FR-1031/S2 an approved id taken fails naming it and both changes, renumbering nothing",
       ctx do
    collide(ctx, "approved")
    before = head(ctx.lane)

    assert {:error, message} = Handback.run(ctx.lane, base: "main", command: ["true"])
    assert message =~ "fixture-lane/FR-200"
    assert message =~ "lane-change"
    assert message =~ "base-change"

    assert head(ctx.lane) == before
    assert read(ctx.lane, "test/lane_test.exs") =~ "fixture-lane/FR-200\n"
  end

  test "a collision the lane did not bring is left to the ids check", ctx do
    change(ctx.main, "base-change", %{
      "specs/fixture-lane/spec.md" => requirement("fixture-lane/FR-199", "Hold the base again")
    })

    commit(ctx.main, "base change")
    before = head(ctx.lane)

    assert {:ok, _verdict} = Handback.run(ctx.lane, base: "main", command: ["true"])
    assert head(ctx.lane) == before
  end

  test "a hand-back in this suite leaves the machine's temporary directory to its owners",
       ctx do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])

    trial =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-handback-#{String.trim(pid)}-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(trial)
    on_exit(fn -> File.rm_rf(trial) end)

    assert {:ok, _verdict} = Handback.run(ctx.lane, base: "main", command: ["true"])
    assert File.dir?(trial)
  end
end
