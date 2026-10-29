defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Experiment do
  @moduledoc """
  Promoted out of the archived change derive-races-and-declare-test-state.

  An eval experiment's row seen through two actions: `:pause`, guarded by
  `RequireState`, and `:pause_unguarded`, the same write with the guard removed.
  """
  use Ash.Resource,
    domain: Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("engine_eval_experiments")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:status, :atom, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read])

    update :pause do
      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(set_attribute(:status, :paused))
    end

    update :pause_unguarded do
      require_atomic?(false)
      change(set_attribute(:status, :paused))
    end
  end
end

defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Seeds do
  @moduledoc "Seeds a running eval experiment and reads it back through the contract resource."

  def seed(Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Experiment, attributes) do
    status = Map.fetch!(Map.new(attributes), :status)
    key = "race-#{System.unique_integer([:positive])}"

    experiment =
      Ash.Seed.seed!(Lagrange.Engine.Evals.Experiment, %{
        key: key,
        hypothesis: "one winner",
        status: status,
        routes: [:echo],
        allocation_percent: 10,
        author_id: Ash.UUID.generate()
      })

    Ash.get!(
      Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Experiment,
      experiment.id,
      authorize?: false
    )
  end
end

defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.RacesTest do
  @moduledoc """
  `testing/FR-038`: one-winner races derived from a resource's
  `RequireState` guards, and the engine kit's expiry-against-decision race.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Experiment

  @moduletag given: [:tenant, scope: :platform_admin]

  @transitions Module.concat([Lagrange, Resource, Test, Transitions])
  @race Module.concat([Lagrange, Engine, Test, Race])

  defp compile(source) do
    [{module, _}] =
      source
      |> Code.compile_string()
      |> Enum.filter(fn {module, _} -> function_exported?(module, :__ex_unit__, 0) end)

    module
  end

  defp run_tests(module, context) do
    for test <- module.__ex_unit__().tests do
      try do
        apply(module, test.name, [Map.merge(context, test.tags)])
        {test.name, :passed}
      rescue
        error in ExUnit.AssertionError -> {test.name, {:failed, error.message}}
      end
    end
  end

  describe "one-winner races derived from a guard" do
    @describetag scenario: "testing/FR-038/S1"

    test "a suite that uses the kit derives a one-winner test per guarded action", context do
      module =
        compile("""
        defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.ExperimentRacesTest do
          use ExUnit.Case, register: false
          use Lagrange.Resource.Test.Transitions,
            resource: Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Experiment,
            callers: 8,
            seed: {Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Seeds, :seed}
        end
        """)

      results = run_tests(module, context)

      assert [{name, :passed}] =
               Enum.filter(results, fn {name, _} -> name |> to_string() =~ ":pause" end)

      refute to_string(name) =~ "pause_unguarded"
    end

    @tag subject: "Lagrange.Resource.Test.Transitions/eight-callers-one-succeeds"
    test "eight callers from the guarded state: one succeeds, seven are refused naming it" do
      assert apply(@transitions, :guarded, [Experiment]) == [pause: [:running]]

      result =
        apply(@transitions, :race, [
          Experiment,
          :pause,
          [
            callers: 8,
            seed: {Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Seeds, :seed}
          ]
        ])

      assert length(result.ok) == 1
      assert length(result.refused) == 7
      assert result.other == []
      for error <- result.refused, do: assert(Exception.message(error) =~ ":running")
      assert apply(@transitions, :one_winner, [result, [:running]]) == :ok
    end

    @tag subject: "Lagrange.Resource.Test.Transitions/guard-removed-check-fails"
    test "with the guard removed, the derived check fails" do
      result =
        apply(@transitions, :race, [
          Experiment,
          :pause_unguarded,
          [
            callers: 8,
            from: [:running],
            seed: {Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.Seeds, :seed}
          ]
        ])

      assert length(result.ok) > 1
      assert {:error, message} = apply(@transitions, :one_winner, [result, [:running]])
      assert message =~ "pause_unguarded"
    end
  end

  describe "the expiry-against-decision race" do
    @describetag scenario: "testing/FR-038/S2"

    test "a declared race(:expire, :decide, one_winner: true) passes", context do
      module =
        compile("""
        defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.DeriveRaces.GateRaceTest do
          use ExUnit.Case, register: false
          import Lagrange.Engine.Test.Race

          race(:expire, :decide, one_winner: true, run: {Lagrange.Engine.Test.EchoPipeline, "race it"})
        end
        """)

      assert [{_name, :passed}] = run_tests(module, context)
    end

    @tag subject: "Lagrange.Engine.Test.Race/one-of-expiry-and-decision-changes-run"
    test "exactly one of the expiry and the decision changes the run", %{scope: scope} do
      for _round <- 1..4 do
        parked =
          Lagrange.Engine.Test.run(Lagrange.Engine.Test.EchoPipeline, "race it", scope: scope)

        assert parked.gate.state == :open

        outcome = apply(@race, :check, [parked, :expire, :decide, []])

        assert [winner] = outcome.changed
        assert [loser] = outcome.refused
        assert Enum.sort([winner, loser]) == [:decide, :expire]

        gate = Ash.get!(Lagrange.Engine.Gate, parked.gate.id, authorize?: false)
        run = Ash.get!(Lagrange.Engine.Run, parked.run.id, authorize?: false)

        case winner do
          :expire ->
            assert gate.state == :expired
            assert run.state == :expired

          :decide ->
            assert gate.state == :decided
            refute run.state == :expired
        end
      end
    end
  end
end
