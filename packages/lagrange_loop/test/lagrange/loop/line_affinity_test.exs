defmodule Lagrange.Loop.LineAffinityTest do
  # protects: coding-loop/FR-349 the watch puts changes in one line when the
  # Jaccard index of their app sets with the line's first change reaches
  # line_affinity, dependents join under the same test, and line_affinity:
  # 1.0 restores the equal-set rule.
  use Lagrange.Loop.Case, async: true

  setup do: Lagrange.Loop.Limits.set_turns(8)

  @models "models: [coder: \"opus\", fallback: \"sonnet\"]"

  defp change(name, apps, n, meta \\ "status: approved\n") do
    lines = for i <- 1..n, do: "1.#{i} Edit `lib/#{name}#{i}.ex` {tokens: 1000}"
    planned(meta, %{tasks: tasks(lines), contract: contract_of([], apps)})
  end

  defp config(extra \\ ""), do: "[line_tasks: 12, #{@models}#{extra}]"

  defp jaccard(a, b) do
    a = MapSet.new(a)
    b = MapSet.new(b)
    MapSet.size(MapSet.intersection(a, b)) / MapSet.size(MapSet.union(a, b))
  end

  @tag scenario: "coding-loop/FR-349/S1"
  test "overlapping app sets share a line", %{dir: dir} do
    # C {stock, ledger} against D {stock}: 1 of 2.
    assert jaccard(~w(stock ledger), ~w(stock)) == 0.5

    root =
      repo!(dir, %{"c" => change("c", ~w(stock ledger), 3), "d" => change("d", ~w(stock), 4)},
        config: config()
      )

    assert tick(root).start == [["c", "d"]]
  end

  @tag scenario: "coding-loop/FR-349/S2"
  test "line_affinity 1.0 is the equal-set rule", %{dir: dir} do
    root =
      repo!(dir, %{"c" => change("c", ~w(stock ledger), 3), "d" => change("d", ~w(stock), 4)},
        config: config(", line_affinity: 1.0")
      )

    assert tick(root).start == [["c"], ["d"]]
  end

  @tag scenario: "coding-loop/FR-349/S3"
  test "a change with disjoint apps starts in a line of its own", %{dir: dir} do
    assert jaccard(~w(stock ledger), ~w(billing)) == 0.0

    root =
      repo!(
        dir,
        %{
          "c" => change("c", ~w(stock ledger), 3),
          "d" => change("d", ~w(stock), 4),
          "e" => change("e", ~w(billing), 1)
        },
        config: config()
      )

    assert tick(root).start == [["c", "d"], ["e"]]
  end

  @tag scenario: "coding-loop/FR-349/S4"
  test "a dependent joins its dependency's line by affinity", %{dir: dir} do
    # F {ledger} against the first change C {stock, ledger}: 1 of 2.
    assert jaccard(~w(ledger), ~w(stock ledger)) == 0.5

    root =
      repo!(
        dir,
        %{
          "c" => change("c", ~w(stock ledger), 3),
          "d" => change("d", ~w(stock), 4),
          "f" => change("f", ~w(ledger), 1, "status: approved\ndepends_on: [c]\n")
        },
        config: config()
      )

    assert tick(root).start == [["c", "d", "f"]]
    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    assert_received {:started, "code", ["c", "d", "f"], opts}

    steps =
      for {name, n} <- [{"c", 3}, {"d", 4}, {"f", 1}],
          i <- 1..n,
          do: %{write: %{"lib/#{name}#{i}.ex" => "ok"}}

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c", "d", "f"], steps, depends: opts[:depends], loop: opts[:loop])

    run = String.slice(loop.id, 0, 8)
    assert [%{change: "f", data: %{"from" => from}}] = events(loop, "branch_cut")
    assert from == "loop/c/#{run}"
  end

  defp pathed(paths), do: planned("status: approved\n", %{tasks: tasks(paths)})

  @tag scenario: "coding-loop/FR-349/S5"
  test "changes of a product that names no app share a line by their paths", %{dir: dir} do
    g =
      pathed([
        "1.1 Edit `lib/shop/orders/g1.ex` {tokens: 1000}",
        "1.2 Edit `lib/shop/orders/g2.ex` {tokens: 1000}",
        "1.3 Edit `test/shop/orders/g_test.exs` {tokens: 1000}"
      ])

    h =
      pathed([
        "1.1 Edit `lib/shop/orders/h1.ex` {tokens: 1000}",
        "1.2 Edit `lib/shop/orders/h2.ex` {tokens: 1000}",
        "1.3 Edit `lib/shop/orders/h3.ex` {tokens: 1000}",
        "1.4 Edit `test/shop/h_test.exs` {tokens: 1000}"
      ])

    # G: lib/, lib/shop/, lib/shop/orders/, test/, test/shop/, test/shop/orders/; H: 5 of those.
    assert jaccard(
             ~w(lib/ lib/shop/ lib/shop/orders/ test/ test/shop/ test/shop/orders/),
             ~w(lib/ lib/shop/ lib/shop/orders/ test/ test/shop/)
           ) > 0.5

    root = repo!(dir, %{"g" => g, "h" => h}, config: config())
    assert tick(root).start == [["g", "h"]]
  end

  @tag scenario: "coding-loop/FR-349/S6"
  test "a change with no app and no path starts in a line of its own", %{dir: dir} do
    g = pathed(["1.1 Edit `lib/shop/orders/g1.ex` {tokens: 1000}"])
    h = pathed(["1.1 Edit `lib/shop/orders/h1.ex` {tokens: 1000}"])
    k = pathed(["1.1 Do the work {tokens: 1000}"])

    root = repo!(dir, %{"g" => g, "h" => h, "k" => k}, config: config())
    assert tick(root).start == [["g", "h"], ["k"]]
  end

  test "two lines whose paths collide never start side by side", %{dir: dir} do
    a =
      pathed([
        "1.1 Edit `lib/a/one.ex` {tokens: 1000}",
        "1.2 Edit `lib/a/b/c/d.ex` {tokens: 1000}"
      ])

    b =
      pathed([
        "1.1 Edit `lib/a/one.ex` {tokens: 1000}",
        "1.2 Edit `test/x/y/z.exs` {tokens: 1000}"
      ])

    root = repo!(dir, %{"a" => a, "b" => b}, config: config(", line_affinity: 1.0"))
    tick = tick(root)
    assert tick.start == [["a"]]
    assert {"b", "waiting on " <> _} = List.keyfind(tick.waiting, "b", 0)
  end

  test "config load refuses a line_affinity out of range", %{dir: dir} do
    root = repo!(dir, %{"c" => change("c", ~w(stock), 1)}, config: config(", line_affinity: 1.5"))

    {{:refused, reasons}, script} = run_loop(root, ["c"], [])
    assert Enum.any?(reasons, &(&1 =~ ~r/^loop: \[line_affinity: 1\.5\] /)), inspect(reasons)
    assert ScriptedAgent.requests(script) == []
  end
end
