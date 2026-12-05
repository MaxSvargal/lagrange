if Mix.env() == :test do
  defmodule Lagrange.Resource.TestKit.Kit do
    @moduledoc """
    The kit of `Lagrange.Resource.Verification` (`testing/FR-1267`): one law
    per derivation that runs today, each with the requirement it grades and
    the declaration mutant it must catch (`verification/FR-1240`, proven by
    `kit_mutants_test.exs`). The example, property and sequence laws run
    through `Lagrange.Examples` as the configured product's actors; the
    tenant laws through `LagrangeTestKit.TenantIsolation`; the identity and
    round-trip laws write to the resource's store (`verification/FR-1243`).
    """
    @moduledoc tier: :internal

    use Boundary, top_level?: true, deps: [Lagrange.Resource.Verification, Lagrange.TestKit.Laws]

    @behaviour LagrangeTestKit.Kit

    alias Lagrange.Examples.{
      Derive,
      Generated,
      Given,
      Golden,
      Product,
      Properties,
      RelationLaws,
      RoundTrip,
      Runner,
      Sequence
    }

    alias Lagrange.Resource.Verification
    alias Lagrange.Resource.Verification.Info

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
          "give an accepted attribute a type with no generator, so no base input builds",
          &base_example/1
        ),
        law(
          :access_refusals,
          "verification/FR-013",
          [:policy],
          "drop the action's policy, so every actor kind may run it",
          &access/1
        ),
        law(
          :transition_refusals,
          "verification/FR-014",
          [:transition],
          "drop an action's state guard, so it runs from a state the table refuses",
          &transitions/1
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
          "let an action bypass the resource's multitenancy",
          &tenant_isolation/1
        ),
        law(
          :identity,
          "verification/FR-1243",
          [:identity],
          "drop the identity's unique index",
          &identity/1
        ),
        law(
          :round_trip,
          "verification/FR-1243",
          [:attribute],
          "store an attribute in a column that loses part of its value",
          &round_trip/1
        ),
        law(
          :golden,
          "verification/FR-1245",
          [:golden],
          "render the form without its rounding",
          &golden/1
        ),
        law(
          :commutes,
          "verification/FR-1244",
          [:commutes],
          "let an action write what it read of a running total",
          &relations(&1, Verification.Commutes)
        ),
        law(
          :conserves,
          "verification/FR-1244",
          [:conserves],
          "round one side of a move of the measure",
          &relations(&1, Verification.Conserves)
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
        Enum.map(Info.goldens(resource), &{:golden, &1.name}) ++
        Enum.map(Info.relations(resource), &relation/1) ++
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

    @impl true
    defdelegate assert_laws(domains, opts), to: Lagrange.TestKit.Laws

    defp law(key, requirement, covers, mutant, run),
      do: %{key: key, requirement: requirement, covers: covers, mutant: mutant, run: run}

    defp base_example(resource) do
      for action <- examined(resource) do
        case Derive.generated({resource, action.name}) do
          {:unbuildable, reason} -> flunk(resource, action.name, "no base example: #{reason}")
          _built -> :ok
        end
      end

      :ok
    end

    # An action that declares `:forbidden` refuses some actor kind, and each
    # row and input a `forbid_if` names is refused.
    defp access(resource) do
      for %{action: name, outcomes: outcomes} <- Info.outcomes(resource),
          :forbidden in outcomes do
        kinds = [:anonymous, :other_tenant | Product.impl().actor_kinds()]

        if not Enum.any?(kinds, &(answer(resource, name, &1) == :forbidden)),
          do: flunk(resource, name, "declares :forbidden, yet no actor kind is refused")
      end

      derived(resource, fn {_base, change}, outcome ->
        outcome == :forbidden and is_tuple(change) and elem(change, 0) in [:record, :input]
      end)
    end

    defp transitions(resource) do
      derived(resource, fn {_base, change}, outcome ->
        match?({:record, _attribute, _value}, change) and outcome != :forbidden
      end)
    end

    defp derived(resource, derived?) do
      for action <- examined(resource),
          {:ok, _base, derived} <- [Derive.generated({resource, action.name})],
          %{derived: {_, change} = from, outcome: outcome} = example <- derived,
          derived?.(from, outcome) do
        actual = answer(resource, action.name, example.actor, change)

        if actual != outcome do
          flunk(
            resource,
            action.name,
            "#{example.name}: expected #{inspect(outcome)}, got #{inspect(actual)}"
          )
        end
      end

      :ok
    end

    defp examined(resource) do
      for action <- Ash.Resource.Info.actions(resource),
          action.type != :action,
          is_nil(Info.untested(resource, action.name)),
          do: action
    end

    # The outcome of one real call of the action's base input as `kind`.
    defp answer(resource, name, kind, change \\ nil) do
      product = Product.impl()
      tenant = product.tenant([])
      {actor, scope} = Given.actor(kind, tenant, product)
      values = resource |> Generated.values(name) |> changed(resource, change)

      built =
        Given.seed_given(values.given, %{tenant: tenant, actor: actor, scope: scope}, resource)

      example = %{
        key: "#{inspect(resource)}.#{name}",
        on: :row,
        values: Given.resolve(values, [:input], built)
      }

      with {:ok, _value} <- Runner.action(resource, name, example, built), do: :ok
    end

    defp changed(values, resource, {:record, attribute, value}) do
      Map.update!(values, :given, fn given ->
        Keyword.update!(given, :row, fn {^resource, row} ->
          {resource, Map.put(row, attribute, value)}
        end)
      end)
    end

    defp changed(values, _resource, {:input, attribute, value}),
      do: Map.update!(values, :input, &Map.put(&1, attribute, value))

    defp changed(values, _resource, nil), do: values

    defp outcome_property(resource) do
      for action <- Properties.derived(resource),
          do: Properties.outcome(resource, action, context(resource))

      :ok
    end

    defp sequence(resource) do
      moves? =
        AshStateMachine in Spark.extensions(resource) or Info.transitions(resource) != []

      if moves? and Sequence.commands(resource) != [],
        do: Sequence.resource(resource, context(resource)),
        else: :ok
    end

    defp context(resource), do: %{file: "#{inspect(resource)}", line: 0}

    defp guarded(resource) do
      if Code.ensure_loaded?(@races), do: apply(@races, :guarded, [resource]), else: []
    end

    # A declared transition is raced whether or not it is guarded: a dropped guard is the mutant.
    defp race(resource) do
      for {action, states} <- raced(resource) do
        result = engine(@races, :race, [resource, action, [from: states]])

        with {:error, message} <- engine(@races, :one_winner, [result, states]),
             do: flunk(resource, action, message)
      end

      :ok
    end

    defp raced(resource) do
      declared =
        for %{action: name, from: from, attribute: attribute} <- Info.transitions(resource),
            writes?(Ash.Resource.Info.action(resource, name), attribute),
            do: {name, from}

      Enum.uniq_by(guarded(resource) ++ declared, &elem(&1, 0))
    end

    defp writes?(%{type: :update, changes: changes}, attribute) do
      Enum.any?(changes, fn
        %{change: {Ash.Resource.Change.SetAttribute, opts}} -> opts[:attribute] == attribute
        %{change: {AshStateMachine.BuiltinChanges.TransitionState, _opts}} -> true
        _other -> false
      end)
    end

    defp writes?(_action, _attribute), do: false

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

    defp identity(resource) do
      for identity <- RoundTrip.identities(resource), do: RoundTrip.identity!(resource, identity)
    end

    defp round_trip(resource) do
      for attribute <- RoundTrip.attributes(resource),
          do: RoundTrip.attribute!(resource, attribute, context(resource))

      :ok
    end

    defp golden(resource) do
      for golden <- Info.goldens(resource), do: Golden.check!(resource, golden)
      :ok
    end

    defp relation(%Verification.Commutes{actions: actions}), do: {:commutes, actions}
    defp relation(%Verification.Conserves{measure: measure}), do: {:conserves, measure}

    defp relations(resource, kind) do
      for %^kind{} = law <- Info.relations(resource),
          do: RelationLaws.check(resource, law, context(resource))

      :ok
    end

    defp engine(module, fun, args) do
      if Code.ensure_loaded?(module) and function_exported?(module, fun, length(args)) do
        apply(module, fun, args)
      else
        raise ExUnit.AssertionError,
          message:
            "#{inspect(__MODULE__)}: #{inspect(module)}.#{fun}/#{length(args)} is not loaded; " <>
              "the law runs through it"
      end
    end

    defp flunk(resource, action, message),
      do: raise(ExUnit.AssertionError, message: "#{inspect(resource)}.#{action}: #{message}")
  end
end
