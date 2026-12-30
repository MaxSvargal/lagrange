defmodule Lagrange.Loop.InFlightUnitsTest do
  # protects: coding-loop/FR-552 every unit that runs a loop, a turn or a gate on the host
  # counts against the turn limit, once, and the wait line names them by kind.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Limits, Watch}

  @slice "lagrange-runs.slice"
  @run "ExecStart={ path=mix ; argv[]=mix lagrange.loop run ; }"

  import Lagrange.Loop.UnitManager, only: [manager!: 2]

  defp loops(n), do: for(i <- 1..n, do: {"lagrange-loop-#{hex(i)}.service", @slice, @run})

  defp named(kind, n),
    do: for(i <- 1..n, do: {"lagrange-loop-#{kind}-#{hex(i)}.service", @slice, @run})

  defp hex(i), do: i |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(8, "0")

  defp watch_tick(dir, bin) do
    root = repo!(dir, Map.new(~w(a b c d), &{&1, planned()}))

    Watch.tick(root,
      base: "main",
      worktrees: Path.join(Path.dirname(root), "worktrees"),
      path: bin <> ":" <> System.get_env("PATH", "")
    )
  end

  @tag scenario: "coding-loop/FR-552/S1"
  test "hand-started units fill the limit", %{dir: dir} do
    bin = manager!(dir, loops(9) ++ named("resume", 5) ++ named("rerun", 3) ++ named("answer", 1))
    Limits.set_turns(18)

    decision = watch_tick(dir, bin)

    assert decision.start == []

    assert Enum.any?(
             decision.waiting,
             fn {_change, line} ->
               line =~ "18 of 18 in flight: 9 loop, 5 resume, 3 rerun, 1 answer"
             end
           )
  end

  @tag scenario: "coding-loop/FR-552/S2"
  test "a loop unit outside the slice counts", %{dir: dir} do
    outside = {"lagrange-loop-resume-0000abcd.service", "app.slice", @run}
    bin = manager!(dir, loops(2) ++ [outside])
    Limits.set_turns(4)

    assert [_one] = watch_tick(dir, bin).start
  end

  @tag scenario: "coding-loop/FR-552/S3"
  test "the watch's own unit does not count", %{dir: dir} do
    watch =
      {"lagrange-loop-product.service", "app.slice",
       "ExecStart={ argv[]=mix lagrange.loop watch ; }"}

    bin = manager!(dir, [watch])
    Limits.set_turns(2)

    assert Limits.in_flight(bin) == %{}
    assert [_, _] = watch_tick(dir, bin).start
  end

  @tag scenario: "coding-loop/FR-552/S4"
  test "a staging gate scope counts", %{dir: dir} do
    gate = {"lagrange-gate-0a1b2c3-1700000000.scope", @slice, "ExecStart="}
    bin = manager!(dir, loops(1) ++ [gate])
    Limits.set_turns(2)

    decision = watch_tick(dir, bin)

    assert decision.start == []

    assert Enum.any?(decision.waiting, fn {_change, line} ->
             line =~ "in flight: 1 gate, 1 loop"
           end)
  end

  @tag scenario: "coding-loop/FR-552/S5"
  test "a unit is counted once", %{dir: dir} do
    bin = manager!(dir, loops(2))
    for {unit, _, _} <- loops(2), do: File.write!(Path.join([bin, "twice", unit]), "")
    Limits.set_turns(3)

    assert [_one] = watch_tick(dir, bin).start
  end
end
