defmodule Mix.Tasks.Gatehouse.Openspec.RenumberTest do
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.IdReservations
  alias Mix.Tasks.Gatehouse.Openspec.Renumber

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    main = Path.join(dir, "main")
    put(main, "openspec/specs/fixture-lane/spec.md", requirement("fixture-lane/FR-199", "Hold"))
    put(main, "openspec/changes/.keep", "")
    put(main, ".gatehouse.exs", "[extensions: [Gatehouse.OpenSpec]]\n")
    git_init(main)
    commit(main, "base")

    lane = Path.join(dir, "lane")
    git(main, ["worktree", "add", "-q", "-b", "lane", lane])

    {:ok, main: main, lane: lane}
  end

  defp requirement(id, title) do
    "## ADDED Requirements\n\n### Requirement: `#{id}` - #{title}\n\nIt SHALL #{title}.\n\n" <>
      "#### Scenario: one {##{id}/S1}\n- **WHEN** it runs\n- **THEN** it holds\n"
  end

  @lane_files %{
    "openspec/changes/lane-change/specs/fixture-lane/spec.md" =>
      "## ADDED Requirements\n\n### Requirement: `fixture-lane/FR-200` - Paint\n\nIt SHALL paint.\n\n" <>
        "#### Scenario: one {#fixture-lane/FR-200/S1}\n- **WHEN** it runs\n- **THEN** it holds\n",
    "openspec/changes/lane-change/tasks.md" => "- [ ] 1.1 Test `fixture-lane/FR-200/S1`.\n",
    "openspec/changes/lane-change/proposed/contract.yaml" =>
      "scenarios:\n  - id: fixture-lane/FR-200/S1\n",
    "test/lane_test.exs" =>
      "# protects: fixture-lane/FR-200\n# not fixture-lane/FR-20 nor fixture-lane/FR-200a\n"
  }

  # The lane's change adds `fixture-lane/FR-200`; the base adds it in another
  # change, and the lane merges the base.
  defp collide(ctx, status) do
    for {path, body} <- @lane_files, do: put(ctx.lane, path, body)
    put(ctx.lane, "openspec/changes/lane-change/.openspec.yaml", "status: #{status}\n")
    commit(ctx.lane, "lane change")

    change(ctx.main, "base-change", %{
      "specs/fixture-lane/spec.md" => requirement("fixture-lane/FR-200", "Hold again")
    })

    commit(ctx.main, "base change")
    git(ctx.lane, ["merge", "-q", "--no-edit", "main"])
  end

  defp read(root, path), do: File.read!(Path.join(root, path))

  defp snapshot(root),
    do: Map.new(Path.wildcard(Path.join(root, "**/*.*"), match_dot: true), &{&1, File.read!(&1)})

  defp run_task(ctx, change) do
    File.cd!(ctx.lane, fn -> Renumber.run([change, "--base", "main"]) end)
  end

  defp printed do
    receive do
      {:mix_shell, _kind, [text]} -> text <> printed()
    after
      0 -> ""
    end
  end

  @tag scenario: "verification/FR-1382/S1"
  test "a draft's taken id moves everywhere the branch wrote it, reserved", ctx do
    collide(ctx, "draft")
    base_spec = read(ctx.lane, "openspec/changes/base-change/specs/fixture-lane/spec.md")

    run_task(ctx, "lane-change")

    spec = read(ctx.lane, "openspec/changes/lane-change/specs/fixture-lane/spec.md")
    assert spec =~ "`fixture-lane/FR-201`"
    assert spec =~ "{#fixture-lane/FR-201/S1}"
    refute spec =~ "FR-200"
    assert read(ctx.lane, "openspec/changes/lane-change/tasks.md") =~ "`fixture-lane/FR-201/S1`"

    assert read(ctx.lane, "openspec/changes/lane-change/proposed/contract.yaml") =~
             "id: fixture-lane/FR-201/S1\n"

    assert read(ctx.lane, "test/lane_test.exs") ==
             "# protects: fixture-lane/FR-201\n# not fixture-lane/FR-20 nor fixture-lane/FR-200a\n"

    assert read(ctx.lane, "openspec/changes/base-change/specs/fixture-lane/spec.md") == base_spec
    assert "fixture-lane/FR-201" in Enum.map(IdReservations.live(ctx.lane, "openspec"), & &1.id)
    assert printed() =~ "fixture-lane/FR-200 is now fixture-lane/FR-201"
  end

  @tag scenario: "verification/FR-1382/S2"
  test "a change past draft is refused and nothing is written", ctx do
    collide(ctx, "approved")
    before = snapshot(ctx.lane)

    error = assert_raise Mix.Error, fn -> run_task(ctx, "lane-change") end
    assert error.message =~ "approved"
    assert error.message =~ "renumber-approved-ids-through-a-proposed-contract"
    assert snapshot(ctx.lane) == before
  end

  @tag scenario: "verification/FR-1382/S3"
  test "nothing collides: exit 0 and no file changes", ctx do
    for {path, body} <- @lane_files, do: put(ctx.lane, path, body)
    put(ctx.lane, "openspec/changes/lane-change/.openspec.yaml", "status: draft\n")
    commit(ctx.lane, "lane change")
    before = snapshot(ctx.lane)

    run_task(ctx, "lane-change")

    assert printed() =~ "nothing collides"
    assert snapshot(ctx.lane) == before
  end
end
