if Mix.env() == :test do
  defmodule Lagrange.Resource.TestKit.Kit do
    @moduledoc """
    The kit of `Lagrange.Resource.Verification` (`testing/FR-1267`): one law
    per derivation that runs today, each with the requirement it grades and
    the declaration mutant it must catch. The example, property and
    sequence laws run through `Lagrange.Examples`, which `lagrange_engine`'s
    test kit holds; the tenant laws through `LagrangeTestKit.TenantIsolation`.
    Identities and attributes are facts no law covers yet.
    """
    @moduledoc tier: :internal

    use Boundary, top_level?: true, check: [in: false, out: false]

    @behaviour LagrangeTestKit.Kit

    alias Lagrange.Resource.Verification
    alias Lagrange.Resource.Verification.Info

    @derive_module Lagrange.Examples.Derive
    @properties Lagrange.Examples.Properties
    @sequence Lagrange.Examples.Sequence
    @races Lagrange.Resource.Test.Transitions

    @impl true
    def extensions, do: [Verification]

    @impl true
    def verifiers(Verification), do: Verification.verifiers()

    @impl true
    def generators(Verification), do: [Ash.Generator]

    @impl true
    def laws(Verification) do
      [
        law(
          :base_example,
          "verification/FR-059",
          [:action],
          "make an accepted attribute's constraint unsatisfiable, so no base input builds",
          &base_example/1
        ),
        law(
          :access_refusals,
          "verification/FR-013",
          [:policy],
          "drop the action's policy, so no refusal is derived",
          &derived(&1, :access)
        ),
        law(
          :transition_refusals,
          "verification/FR-014",
          [:transition],
          "add a transition from a state the table refuses",
          &derived(&1, :transition)
        ),
        law(
          :outcome_property,
          "verification/FR-016",
          [:outcome],
          "drop an action's declared outcome",
          &outcome_property/1
        ),
        law(
          :sequence,
          "verification/FR-018",
          [:state],
          "let an update leave a state the transition table does not name",
          &sequence/1
        ),
        law(
          :transition_race,
          "testing/FR-038",
          [:guard],
          "remove the guard of a guarded transition, so two callers both win",
          &race/1
        ),
        law(
          :tenant_required,
          "testing/FR-1086",
          [:tenancy],
          "make the resource's multitenancy global",
          &tenant_required/1
        ),
        law(
          :tenant_isolation,
          "testing/FR-296",
          [:tenancy],
          "drop the tenant policy from the resource's table",
          &tenant_isolation/1
        )
      ]
    end

    @impl true
    def facts(resource) do
      actions = Ash.Resource.Info.actions(resource)
      policies? = Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource)

      Enum.map(actions, &{:action, &1.name}) ++
        if(policies?, do: Enum.map(actions, &{:policy, &1.name}), else: []) ++
        Enum.map(Info.outcomes(resource), &{:outcome, &1.action}) ++
        Enum.map(Info.transitions(resource), &{:transition, &1.action}) ++
        Enum.map(Info.states(resource), &{:state, &1.name}) ++
        Enum.map(guarded(resource), &{:guard, elem(&1, 0)}) ++
        if(Ash.Resource.Info.multitenancy_strategy(resource),
          do: [{:tenancy, resource}],
          else: []
        ) ++
        Enum.map(Ash.Resource.Info.identities(resource), &{:identity, &1.name}) ++
        Enum.map(Ash.Resource.Info.public_attributes(resource), &{:attribute, &1.name})
    end

    @impl true
    def custom(resource), do: Enum.map(Info.untested(resource), &{:action, &1.action, &1.reason})

    @impl true
    def ceiling, do: "hand_lines.ceiling"

    defp law(key, requirement, covers, mutant, run),
      do: %{key: key, requirement: requirement, covers: covers, mutant: mutant, run: run}

    defp base_example(resource) do
      for action <- Ash.Resource.Info.actions(resource),
          is_nil(Info.untested(resource, action.name)) do
        case engine(@derive_module, :generated, [{resource, action.name}]) do
          {:ok, _base, _derived} -> :ok
          {:skipped, _reason} -> :ok
          {:unbuildable, reason} -> flunk(resource, action.name, "no base example: #{reason}")
        end
      end

      :ok
    end

    defp derived(resource, _kind) do
      for action <- Ash.Resource.Info.actions(resource),
          is_nil(Info.untested(resource, action.name)),
          do: engine(@derive_module, :generated, [{resource, action.name}])

      :ok
    end

    defp outcome_property(resource) do
      for %{action: action} <- Info.outcomes(resource),
          not engine(@properties, :derives?, [{resource, action}]),
          do: flunk(resource, action, "declares outcomes and derives no property")

      :ok
    end

    defp sequence(resource) do
      if Info.transitions(resource) == [],
        do: :ok,
        else: engine(@sequence, :resource, [resource, %{}])
    end

    defp guarded(resource) do
      if Code.ensure_loaded?(@races), do: apply(@races, :guarded, [resource]), else: []
    end

    defp race(resource) do
      for {action, states} <- guarded(resource) do
        result = engine(@races, :race, [resource, action])

        with {:error, message} <- engine(@races, :one_winner, [result, states]),
             do: flunk(resource, action, message)
      end

      :ok
    end

    defp tenant_required(resource) do
      if Ash.Resource.Info.multitenancy_strategy(resource),
        do: LagrangeTestKit.TenantIsolation.assert_tenant_required([], resources: [resource]),
        else: :ok
    end

    defp tenant_isolation(resource) do
      if Ash.Resource.Info.multitenancy_strategy(resource) &&
           Ash.DataLayer.data_layer(resource) == AshPostgres.DataLayer,
         do: LagrangeTestKit.TenantIsolation.assert_isolated([], resources: [resource]),
         else: :ok
    end

    defp engine(module, fun, args) do
      if Code.ensure_loaded?(module) and function_exported?(module, fun, length(args)) do
        apply(module, fun, args)
      else
        raise ExUnit.AssertionError,
          message:
            "#{inspect(__MODULE__)}: #{inspect(module)}.#{fun}/#{length(args)} is not loaded; " <>
              "the law runs through lagrange_engine's test kit"
      end
    end

    defp flunk(resource, action, message),
      do: raise(ExUnit.AssertionError, message: "#{inspect(resource)}.#{action}: #{message}")
  end
end
