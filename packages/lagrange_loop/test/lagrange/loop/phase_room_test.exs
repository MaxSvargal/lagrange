defmodule Lagrange.Loop.PhaseRoomTest do
  @moduledoc "The watch keeps separate turn, waiting and memory bounds (coding-loop/FR-724), counting only local runs (coding-loop/FR-10185)."
  use Lagrange.Loop.Case, async: true
  alias Lagrange.Loop.{Limits, Watch}
  alias Lagrange.Loop.Store.Loop

  defp tick(dir, phases, limit, memory, config \\ "[]") do
    root = repo!(dir, Map.new(~w(a b c d e f), &{&1, planned()}), config: config)
    Limits.set_turns(limit)

    units =
      for {phase, i} <- Enum.with_index(phases, 1) do
        id = i |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(8, "0")
        owner = if phase, do: "lagrange-loop-#{id}", else: "lagrange-loop-resume-#{id}"

        if phase do
          Loop
          |> Ash.create!(%{repo_root: dir, owner: owner, changes: [id]}, action: :start)
          |> Ash.update!(%{phase: phase, phase_at: DateTime.utc_now()}, action: :phase)
        end

        {owner <> ".service", "lagrange-runs.slice",
         "ExecStart={ path=mix ; argv[]=mix lagrange.loop run ; }"}
      end

    bin = Lagrange.Loop.UnitManager.manager!(dir, units, memory * 2 * 1024 * 1024 * 1024)

    Watch.tick(root,
      base: "main",
      worktrees: Path.join(dir, "worktrees"),
      path: bin <> ":" <> System.get_env("PATH")
    )
  end

  @tag scenario: "coding-loop/FR-724/S1"
  test "waiting gates leave three turn places", %{dir: dir} do
    phases = List.duplicate(:turn, 7) ++ [:boot, :boot, :gate, :gate, :gate, :wait, :wait, :wait]
    decision = tick(dir, phases, 12, 20)
    assert length(decision.start) == 3

    assert Enum.any?(decision.waiting, fn {_, text} ->
             text =~ "12 in boot or turn" and text =~ "6 of 12 in gate or wait"
           end)
  end

  @tag scenario: "coding-loop/FR-724/S2"
  test "the wait limit binds independently", %{dir: dir} do
    decision = tick(dir, [:gate, :gate, :gate, :gate, :turn, :turn], 12, 20, "[gate_waits: 4]")
    assert decision.start == []
    assert Enum.any?(decision.waiting, fn {_, text} -> text =~ "4 of 4 in gate or wait" end)
  end

  @tag scenario: "coding-loop/FR-724/S3"
  test "the memory bound counts waiting units too", %{dir: dir} do
    decision = tick(dir, [:turn, :turn | List.duplicate(:gate, 6)], 12, 8)
    assert decision.start == []
    assert Enum.any?(decision.waiting, fn {_, text} -> text =~ "memory bound of 8" end)
  end

  @tag scenario: "coding-loop/FR-10185/S1"
  test "a gate on a remote seat frees its turn and memory share", %{dir: dir} do
    decision = tick(dir, [:turn, :turn | List.duplicate(:remote, 6)], 12, 8)
    assert decision.start != []
    refute Enum.any?(decision.waiting, fn {_, text} -> text =~ "memory bound of 8" end)
  end

  @tag scenario: "coding-loop/FR-724/S4"
  test "a unit without a loop row consumes a turn", %{dir: dir} do
    assert tick(dir, [:turn, nil], 2, 20).start == []
  end
end
