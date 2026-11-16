defmodule Gatehouse.BudgetShareTest do
  @moduledoc """
  A run in a weighted control group counts the cores its weight owes it, less
  what its own group uses, beside the host's idle cores (`testing/FR-1312`,
  design D1, D2). The share is read over a fake `/proc` and `/sys/fs/cgroup`
  tree under a temporary root, its `cpu.stat` files written twice, one
  second of wall time apart.
  """
  use ExUnit.Case, async: true
  # protects: a prepush slice on a host busy with loop turns starts the lanes its weight pays for

  alias Gatehouse.Budget

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @second 1_000_000
  @user "/user.slice/user-1000.slice/user@1000.service"
  @group @user <> "/prepush.slice/lagrange-prepush-1.service"

  # dev1's tree: the run's service under `prepush.slice` of weight 1000,
  # beside `app.slice` of weight 100; every other level at the default 100
  # with no busy sibling. `use` gives the cores each group used over the
  # window; `weights` overrides a group's weight, `nil` writes none.
  defp tree!(root, use, weights \\ %{}) do
    write!(root, "proc/self/cgroup", "0::#{@group}\n")

    groups =
      Enum.uniq(
        [
          "/user.slice",
          "/user.slice/user-1000.slice",
          @user,
          @user <> "/prepush.slice",
          @group,
          @user <> "/app.slice"
        ] ++ Map.keys(use) ++ Map.keys(weights)
      )

    defaults = %{(@user <> "/prepush.slice") => 1000}

    for group <- groups do
      case Map.get(weights, group, Map.get(defaults, group, 100)) do
        nil -> :ok
        weight -> write!(root, cgroup(group, "cpu.weight"), "#{weight}\n")
      end

      write!(root, cgroup(group, "cpu.stat"), "usage_usec 0\nuser_usec 0\n")
    end

    before = Budget.cpu_sample(root)

    for {group, cores} <- use,
        do: write!(root, cgroup(group, "cpu.stat"), "usage_usec #{round(cores * @second)}\n")

    {before, Budget.cpu_sample(root)}
  end

  defp cgroup(group, file), do: Path.join(["sys/fs/cgroup", group, file])

  defp write!(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "testing/FR-1312/S1"
  test "a heavy slice on a busy host is owed most of it", %{tmp_dir: root} do
    {before, now} = tree!(root, %{@group => 2, (@user <> "/app.slice") => 14})

    # 16 x 1000 / 1100 = 14.5, less the 2 cores the run's group used.
    reading = Budget.reading(0, before, now, @second, 16)
    assert reading == {0, 12}
    assert Budget.cores(reading) == 12
  end

  @tag scenario: "testing/FR-1312/S2"
  test "an idle sibling does not shrink the share", %{tmp_dir: root} do
    # A second sibling of weight 1000 that used no CPU: counting it would
    # read 16 x 1000 / 2100 - 2 = 5, and the host's 13 would stand.
    {before, now} =
      tree!(root, %{@group => 2}, %{(@user <> "/heavy.slice") => 1000})

    reading = Budget.reading(13, before, now, @second, 16)
    assert reading == {13, 14}
    assert Budget.cores(reading) == 14
  end

  # guards: a sibling far below its weighted share keeps only what it uses,
  # or dev1's tunnel.slice of weight 10000 at 0.004 cores owes the run nothing
  @tag scenario: "testing/FR-1312/S5"
  test "a sibling that uses less than its weighted share gives the rest away",
       %{tmp_dir: root} do
    {before, now} =
      tree!(
        root,
        %{@group => 2, "/tunnel.slice" => 0.5, (@user <> "/app.slice") => 14},
        %{"/tunnel.slice" => 10_000}
      )

    # tunnel.slice keeps its 0.5 cores; user.slice is owed the other 15.5,
    # and prepush.slice 15.5 x 1000 / 1100 = 14.09 of them, less 2 used.
    assert Budget.reading(0, before, now, @second, 16) == {0, 12}
  end

  @tag scenario: "testing/FR-1312/S3"
  test "no weight keeps the host reading", %{tmp_dir: root} do
    nothing =
      for group <- ["/user.slice", "/user.slice/user-1000.slice", @user],
          into: %{},
          do: {group, nil}

    weights =
      Map.merge(nothing, %{
        (@user <> "/prepush.slice") => nil,
        @group => nil,
        (@user <> "/app.slice") => nil
      })

    {before, now} = tree!(root, %{@group => 2, (@user <> "/app.slice") => 14}, weights)

    assert before == nil
    assert Budget.reading(3, before, now, @second, 16) == 3
    assert Budget.cores(3) == 3
  end

  test "a run in the root group reads the host alone", %{tmp_dir: root} do
    write!(root, "proc/self/cgroup", "0::/\n")
    assert Budget.cpu_sample(root) == nil
  end
end
