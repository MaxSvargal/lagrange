defmodule Gatehouse.Tests.AffectedTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"
  @c "test/shop/hosting/c_test.exs"

  setup do
    root = Fixture.write!("closure_project", "affected")
    on_exit(fn -> File.rm_rf!(root) end)
    store = Path.join(root, ".store/shop-test-passes")
    %{root: root, store: store, graph: Closure.build(root, ports: Fixture.ports())}
  end

  test "without --since selects every file with no recorded pass or skip", ctx do
    key = ctx.graph |> Closure.keys_in([@a]) |> Map.fetch!(@a)
    Store.record(ctx.store, key)

    assert {:run, selection} = Affected.select(ctx.root, [], graph: ctx.graph, store: ctx.store)
    assert Enum.sort(selection.tests) == Enum.sort(ctx.graph.tests -- [@a])
    assert %{store: store, keys: keys} = selection.run |> File.read!() |> :erlang.binary_to_term()
    assert store == ctx.store
    assert map_size(keys) == 2
    assert Path.basename(Path.dirname(selection.run)) =~ ~r/^shop-test-run-\d+-\d+$/
  end

  @tag scenario: "testing/FR-1422/S2"
  test "--files selects exactly the named files, passed or not", ctx do
    key = ctx.graph |> Closure.keys_in([@a]) |> Map.fetch!(@a)
    Store.record(ctx.store, key)

    assert {:run, %{tests: tests}} =
             Affected.select(ctx.root, ["--files", "#{@a},#{@c},test/gone_test.exs"],
               graph: ctx.graph,
               store: ctx.store
             )

    assert Enum.sort(tests) == [@a, @c]
  end

  test "--dry-run lists the selection and runs nothing", ctx do
    assert :none = Affected.select(ctx.root, ["--dry-run"], graph: ctx.graph, store: ctx.store)
    assert_received {:mix_shell, :info, ["3 of 3 test files selected"]}
  end

  @tag scenario: "testing/FR-1376/S1"
  test "--since with --since-base stops before the graph is read", ctx do
    # Not a graph: any read of it raises something other than Mix.Error.
    unread = :graph_must_not_be_read

    assert_raise Mix.Error, ~r/--since and --since-base .*pass one/, fn ->
      Affected.select(ctx.root, ["--since", "main", "--since-base"],
        graph: unread,
        store: ctx.store
      )
    end

    refute_received {:mix_shell, :info, [_]}
  end

  test "--part keeps the configured part and refuses an unknown one", ctx do
    assert :none =
             Affected.select(ctx.root, ["--part", "rest"], graph: ctx.graph, store: ctx.store)

    assert {:run, %{tests: tests}} =
             Affected.select(ctx.root, ["--part", "core"], graph: ctx.graph, store: ctx.store)

    assert length(tests) == 3

    assert_raise Mix.Error, ~r/one of core, rest/, fn ->
      Affected.select(ctx.root, ["--part", "web"], graph: ctx.graph, store: ctx.store)
    end
  end

  test "the serial lane takes only the machine-global files" do
    lanes = [{"serial", "shop", [], []}, {"plain", "shop", [], []}]
    a = "shop/" <> @a
    c = "shop/" <> @c
    selection = %{tests: [a, c], machine_global: MapSet.new([c])}

    assert Affected.lane_files(lanes, selection, %{}, "serial") ==
             [{"serial", [@c]}, {"plain", [@a, @c]}]

    assert Affected.lane_files(lanes, selection, %{a => true}, "serial") ==
             [{"serial", [@c]}, {"plain", [@c]}]
  end

  test "balanced lanes put the longest file first" do
    assert [{300, ["a"]}, {250, ["b", "c"]}] =
             Affected.balanced(~w(a b c), %{"a" => 300, "b" => 200, "c" => 50}, 2)
  end

  test "a pass recorded under a key that moved during a run is dropped", ctx do
    started = System.os_time(:second)
    key = ctx.graph |> Closure.keys_in([@a]) |> Map.fetch!(@a)
    Store.record(ctx.store, key)

    File.write!(
      Path.join(ctx.root, "lib/shop/hosting/b.ex"),
      "defmodule Shop.Hosting.B do\nend\n"
    )

    assert Affected.moved(ctx.graph, ctx.store, started, ports: Fixture.ports()) == [@a]
    refute Store.passed?(ctx.store, key)
  end

  @tag scenario: "testing/FR-002/S4"
  test "--explain names the changed node or the changed file", ctx do
    GitFixture.repo!(ctx.root, %{})

    File.write!(
      Path.join(ctx.root, "lib/shop/hosting/b.ex"),
      "defmodule Shop.Hosting.B do\n  def go, do: :changed\nend\n"
    )

    args = ["--since", "HEAD", "--explain", "--dry-run"]

    node = Closure.build(ctx.root, mode: :node, ports: Fixture.ports())
    assert :none = Affected.select(ctx.root, args, graph: node, store: ctx.store)
    assert_received {:mix_shell, :info, ["  #{@a}  <- lib/shop/hosting/b.ex: Shop.Hosting.B.go"]}

    module = Closure.build(ctx.root, mode: :module, ports: Fixture.ports())
    assert :none = Affected.select(ctx.root, args, graph: module, store: ctx.store)
    assert_received {:mix_shell, :info, ["  #{@a}  <- lib/shop/hosting/b.ex"]}
  end

  test "the scan cache sits beside the store", ctx do
    assert Affected.cache(ctx.store) == Path.join(Path.dirname(ctx.store), "shop-test-scans.etf")
  end
end
