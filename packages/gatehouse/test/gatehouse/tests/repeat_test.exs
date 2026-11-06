defmodule Gatehouse.Tests.RepeatTest do
  # protects: the seed-repeat's selection and reports, and its `seed_repeat` flake event written before the step fails (testing/FR-009, testing/FR-1083)
  # Sync: node_global -- the seed-repeat scenario replaces the node's lane slot pool.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.{Lanes, Repeat}

  @tag :tmp_dir
  @tag subject: "Gatehouse.Tests.Repeat.selection/4"
  test "only a changed test file that exists under a product app's test tree is selected",
       %{tmp_dir: root} do
    for path <- [
          "apps/a/test/widget_test.exs",
          "apps/a/test/promoted/x/support/fixture/test/order_test.exs",
          "apps/b/test/other_test.exs",
          "packages/p/test/p_test.exs"
        ] do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), "")
    end

    changed = [
      "apps/a/lib/widget.ex",
      "apps/a/test/widget_test.exs",
      "apps/a/test/widget_test.exs",
      "apps/a/test/gone_test.exs",
      "apps/a/test/support/helpers.ex",
      "apps/a/test/promoted/x/support/fixture/test/order_test.exs",
      "packages/p/test/p_test.exs"
    ]

    assert Repeat.selection(changed, root, ["apps/a"], ~r{promoted/(.*/)?support/}) ==
             ["apps/a/test/widget_test.exs"]
  end

  @tag subject: "Gatehouse.Tests.Repeat.changed_dirs/2"
  test "a package repeats when a changed path falls under it, and only then" do
    dirs = ["packages/a", "packages/ab", "packages/c"]

    assert Repeat.changed_dirs(dirs, ["packages/ab/lib/x.ex", "packages/c", "README.md"]) ==
             ["packages/ab"]
  end

  @tag subject: "Gatehouse.Tests.Repeat.package_reports/3"
  test "a seed that ran nothing and a test that follows the seed are each reported" do
    failure = %{test: "test x (A)", file: "test/a_test.exs", detail: "boom", pool: nil}
    results = [{1, [failure]}, {2, []}]

    assert Repeat.package_reports("packages/a", 3, results) == [
             "  packages/a: a seed ran no tests",
             "  packages/a: test x (A) fails with --seed 1\nboom"
           ]

    assert Repeat.package_reports("packages/a", 2, [{1, [failure]}, {2, [failure]}]) == []
  end

  @tag subject: "Gatehouse.Tests.Repeat.package_reports/4"
  test "a seed that ran nothing is reported with its seed and the tail of its output" do
    empty = ["seed 7 ran no tests after 0.5 min; its output ended:\n** (Mix) no space"]

    assert Repeat.package_reports("packages/a", 3, [{1, []}], empty) == [
             "  packages/a: a seed ran no tests",
             "  packages/a: seed 7 ran no tests after 0.5 min; its output ended:\n** (Mix) no space"
           ]
  end

  # A fake `mix` whose one test fails in the odd-numbered of the seeded
  # runs, so it fails under two of four seeds whatever the seeds drawn.
  defp odd_seed_mix!(root) do
    mix = Path.join(root, "bin/mix")
    File.mkdir_p!(Path.dirname(mix))

    File.write!(mix, """
    #!/bin/sh
    [ "$1" = compile ] && exit 0
    if [ $((MIX_TEST_PARTITION % 2)) = 1 ]; then
      printf '\\n  1) test fails under odd seeds (SeedTest)\\n     test/seed_test.exs:4\\n     Assertion failed\\n\\n1 test, 1 failure\\n'
    else
      echo "1 test, 0 failures"
    fi
    """)

    File.chmod!(mix, 0o755)
    mix
  end

  defmodule Pinned do
    @moduledoc false
    def at_once, do: 4
    def cases, do: 2
  end

  @tag :tmp_dir
  @tag subject: "testing/FR-1083/S2"
  test "the seed-repeat", %{tmp_dir: root} do
    Gatehouse.GitFixture.repo!(root, %{"pkg/mix.exs" => "", "pkg/test/seed_test.exs" => ""})
    mix = odd_seed_mix!(root)

    if old = Process.whereis(:gatehouse_lane_slots) do
      ref = Process.monitor(old)
      Process.exit(old, :kill)
      assert_receive {:DOWN, ^ref, :process, _, _}
    end

    Process.register(Lanes.slot_pool(units: 4, free: fn -> nil end), :gatehouse_lane_slots)

    on_exit(fn ->
      if pool = Process.whereis(:gatehouse_lane_slots), do: Process.exit(pool, :kill)
    end)

    assert_raise Mix.Error, ~r/fails under odd seeds/, fn ->
      Repeat.packages(root, ["pkg"], 4, base: "no-such-ref", table: Pinned, mix: mix)
    end

    name_hash =
      :crypto.hash(:sha256, "test fails under odd seeds")
      |> Base.encode16(case: :lower)
      |> binary_part(0, 12)

    assert [%{"source" => "seed_repeat", "data" => data}] =
             Gatehouse.Events.read(root, with_test: true, kind: "flake")

    assert data == %{
             "test" => "pkg/test/seed_test.exs:" <> name_hash,
             "seeds_failed" => 2,
             "seeds_run" => 4
           }
  end
end
