# protects: coding-loop/FR-2181 escalation climbs the declared ladder, counted per task and tier from the event log
defmodule Lagrange.Loop.LadderTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config
  alias Lagrange.Loop.Store.Event
  alias Lagrange.Loop.Turn.Ladder

  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp change(lines),
    do: planned("status: approved\n", %{tasks: tasks(lines), radius: "coupled", spec: @spec_text})

  defp launched(script),
    do:
      for(r <- ScriptedAgent.requests(script), do: {r.model[:model], r.model[:effort], r.resume})

  @tag scenario: "coding-loop/FR-2181/S1"
  test "a standard task that failed once before a loop restart and once after climbs to deep",
       %{dir: dir} do
    root = repo!(dir, %{"c" => change(["1.1 Edit `lib/c1.ex` {tier: standard} {tokens: 1000}"])})

    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: "c",
        task: "1.1",
        kind: "check_failed",
        data: %{"task" => "1.1", "tier" => "standard"}
      },
      action: :record
    )

    steps = [%{write: %{"lib/c1.ex" => "RED 1"}}, %{write: %{"lib/c1.ex" => "ok"}}]
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    config = Config.validate([])
    deep = Config.tier(config, :deep, :coupled)
    assert [_standard, {model, effort, nil}] = launched(script)
    assert {model, effort} == {deep[:model], deep[:effort]}

    assert ["first", "escalate"] = Enum.map(events(loop, "turn"), & &1.data["kind"])
  end

  @tag scenario: "coding-loop/FR-2181/S2"
  test "two tiers on one model still climb, to the deep entry's effort", %{dir: dir} do
    config =
      ~s([tiers: [standard: [model: "sonnet"], deep: [model: "sonnet", effort: "high"]]])

    root =
      repo!(dir, %{"c" => change(["1.1 Edit `lib/c1.ex` {tier: standard} {tokens: 1000}"])},
        config: config
      )

    steps = [
      %{write: %{"lib/c1.ex" => "RED 1"}},
      %{write: %{"lib/c1.ex" => "RED 2"}},
      %{write: %{"lib/c1.ex" => "ok"}}
    ]

    {{:ok, :converged, _loop}, script} = run_loop(root, ["c"], steps)
    assert [_, _, {"sonnet", "high", nil}] = launched(script)
  end

  @tag scenario: "coding-loop/FR-2181/S3"
  test "a cyclic ladder is refused at config load, naming its tiers" do
    error =
      assert_raise ArgumentError, fn ->
        Config.validate(ladder: [standard: {2, :deep}, deep: {2, :standard}])
      end

    assert error.message =~ "deep"
    assert error.message =~ "standard"
    assert error.message =~ "cycle"
  end

  @tag scenario: "coding-loop/FR-2181/S3"
  test "a ladder naming a tier the table lacks is refused, naming the tier" do
    assert_raise ArgumentError, ~r/tier expert/, fn ->
      Config.validate(ladder: [standard: {2, :expert}])
    end
  end

  @tag scenario: "coding-loop/FR-2181/S1"
  test "the default ladder climbs a gate task after one failure and stops at deep" do
    config = Config.validate([])
    assert Ladder.next(config, "gate", %{"gate" => 1}) == "standard"
    assert Ladder.next(config, "mechanical", %{"mechanical" => 2, "standard" => 1}) == "standard"
    assert Ladder.next(config, "mechanical", %{"mechanical" => 2, "standard" => 2}) == "deep"
    assert Ladder.next(config, "deep", %{"deep" => 9}) == "deep"
    refute Ladder.climbs?(config, nil)
  end
end
