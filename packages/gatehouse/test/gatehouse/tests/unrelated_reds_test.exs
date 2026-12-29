# protects: testing/FR-2080
defmodule Gatehouse.Tests.UnrelatedRedsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.UnrelatedReds

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pane "apps/web/test/composer_pane_test.exs"
  @none MapSet.new()

  setup %{tmp_dir: tmp}, do: %{store: Path.join(tmp, "app-test-passes")}

  @tag scenario: "testing/FR-2080/S1"
  test "the second unrelated red quarantines the file", %{store: store} do
    assert UnrelatedReds.judge(store, "tree-a", %{@pane => "boom a"}, @none).red == [@pane]

    assert UnrelatedReds.judge(store, "tree-b", %{@pane => "boom b"}, @none) ==
             %{red: [], quarantined: [@pane]}

    record = UnrelatedReds.quarantine(store, @pane)
    assert record.item == "unrelated-red/#{@pane}"

    assert Enum.map(record.reds, &{&1.tree, &1.message}) == [
             {"tree-a", "boom a"},
             {"tree-b", "boom b"}
           ]

    assert UnrelatedReds.lines(store) == [
             "#{@pane}: quarantined as unrelated-red/#{@pane}, red on unrelated trees tree-a, tree-b"
           ]
  end

  @tag scenario: "testing/FR-2080/S2"
  test "a reached red still fails", %{store: store} do
    UnrelatedReds.judge(store, "tree-a", %{@pane => "boom"}, @none)

    assert UnrelatedReds.judge(store, "tree-b", %{@pane => "boom"}, MapSet.new([@pane])) ==
             %{red: [@pane], quarantined: []}

    assert UnrelatedReds.quarantine(store, @pane) == nil
  end

  @tag scenario: "testing/FR-2080/S3"
  test "a first unrelated red counts and is kept for the next run", %{store: store} do
    assert UnrelatedReds.judge(store, "tree-a", %{@pane => "boom"}, @none) ==
             %{red: [@pane], quarantined: []}

    assert UnrelatedReds.judge(store, "tree-a", %{@pane => "boom"}, @none).red == [@pane]
    assert UnrelatedReds.lines(store) == []
  end

  test "the diff from the base reaches the files whose closure it changes" do
    root = Fixture.write!("closure_project", "unrelated")
    on_exit(fn -> File.rm_rf!(root) end)
    GitFixture.repo!(root, %{})
    GitFixture.git!(root, ["checkout", "-q", "-b", "lane"])

    GitFixture.put!(
      root,
      "lib/shop/hosting/b.ex",
      "defmodule Shop.Hosting.B do\n  def go, do: 2\nend\n"
    )

    GitFixture.commit!(root, "lane")

    a = "test/shop/hosting/a_test.exs"
    c = "test/shop/hosting/c_test.exs"
    assert UnrelatedReds.reached(root, [a, c], "main") == MapSet.new([a])
  end

  @tag scenario: "testing/FR-2080/S4"
  test "a red on the base's own tree counts in every proof of it", %{store: store} do
    root = Fixture.write!("closure_project", "own-tree")
    on_exit(fn -> File.rm_rf!(root) end)
    GitFixture.repo!(root, %{})
    a = "test/shop/hosting/a_test.exs"

    for tree <- ["lane-a", "lane-b"], do: UnrelatedReds.judge(store, tree, %{a => "boom"}, @none)
    assert UnrelatedReds.quarantine(store, a) != nil

    for {proof, at} <- Enum.with_index(["main-a", "main-b"]) do
      GitFixture.put!(root, "lib/shop/hosting/b.ex", "defmodule Shop.Hosting.B#{at} do\nend\n")
      GitFixture.commit!(root, proof)
      reached = UnrelatedReds.reached(root, [a], "main")

      assert UnrelatedReds.judge(store, proof, %{a => "boom"}, reached) ==
               %{red: [a], quarantined: []}
    end
  end
end
