if Mix.env() == :test do
  defmodule Lagrange.TestKit.Laws do
    @moduledoc """
    The resource kit's half of `LagrangeTestKit.Laws.assert_laws/2`, the one
    call of a product's derived laws (`testing/FR-1264`):
    `assert_laws(domains, opts)` runs, per resource,
    each declared invariant's property (`testing/FR-1050`, through
    `Lagrange.Resource.Test.Invariants` when loaded, given
    `invariants: [tenant: ..., inputs: ...]`), each verified action's
    outcome and contract property (`verification/FR-016`, `verification/FR-1248`), the sequence property of a
    transition table (`verification/FR-018`, `verification/FR-1238`) and
    each action law (`testing/FR-1265`) and relation (`verification/FR-1244`). A declaration that gets no property
    fails, naming the resource and the declaration; it prints, per resource,
    the properties it ran and their draw count. `domains` may name resources
    too. `product:` is the product module; `context:` the test's context,
    for the seed line a failure prints.
    """
    @moduledoc tier: :internal

    use Boundary, top_level?: true, deps: [Lagrange.Resource.Verification]

    @compile {:no_warn_undefined, [Lagrange.Resource.Test.Invariants]}

    alias Lagrange.Examples.{ActionLaws, Gate, Info, Properties, RelationLaws, Sequence}
    alias Lagrange.Resource.Invariants
    alias Lagrange.Resource.Verification

    @invariants_kit Lagrange.Resource.Test.Invariants

    @doc "Runs every derived law of `domains`; raises naming each failing or missing one."
    @spec assert_laws(module() | [module()], keyword()) :: :ok
    def assert_laws(domains, opts \\ []) do
      context = Keyword.get(opts, :context, %{file: "assert_laws", line: 0})

      results =
        for resource <- resources(domains),
            {kind, name, run} <- properties(resource, context, opts) do
          {resource, kind, name, attempt(run)}
        end

      report(results)

      case for {resource, kind, name, {:error, why}} <- results,
               do: failure(resource, kind, name, why) do
        [] -> :ok
        failures -> raise ExUnit.AssertionError, message: Enum.join(failures, "\n\n")
      end
    end

    defp resources(domains) do
      domains
      |> List.wrap()
      |> Enum.flat_map(fn module ->
        if Ash.Resource.Info.resource?(module),
          do: [module],
          else: Ash.Domain.Info.resources(module)
      end)
      |> Enum.uniq()
    end

    defp properties(resource, context, opts) do
      invariants(resource, context, opts) ++
        outcomes(resource, context, opts) ++
        sequence(resource, context, opts) ++ laws(resource, context, opts)
    end

    defp invariants(resource, context, opts) do
      for invariant <- Invariants.Info.invariants(resource) do
        {:invariant, invariant.name, fn -> invariant(resource, invariant.name, context, opts) end}
      end
    end

    defp invariant(resource, name, context, opts) do
      if Code.ensure_loaded?(@invariants_kit) do
        runs = drawable!(fn -> @invariants_kit.runs(resource, name) end)
        kit_opts = Keyword.get(opts, :invariants, [])

        Properties.check_runs(
          @invariants_kit.max_runs(),
          "#{inspect(resource)}.#{name}",
          runs,
          context,
          &inspect(&1, limit: :infinity),
          fn run ->
            @invariants_kit.run!(resource, name, run, kit_opts)
            :ok
          end
        )
      else
        {:error, "no property: the invariants kit #{inspect(@invariants_kit)} is not loaded"}
      end
    end

    defp drawable!(build) do
      generator = build.()
      generator |> StreamData.seeded(0) |> Enum.take(1)
      generator
    rescue
      error -> throw({:no_property, "its actions draw no input: #{Exception.message(error)}"})
    end

    defp outcomes(resource, context, opts) do
      if Verification.Info.verified?(resource) do
        for name <- Properties.derived(resource) do
          {:outcome, name,
           fn -> Properties.outcome(resource, name, context, product: opts[:product]) end}
        end
      else
        []
      end
    end

    defp sequence(resource, context, opts) do
      declared? =
        AshStateMachine in Spark.extensions(resource) or
          (Verification.Info.verified?(resource) and Verification.Info.transitions(resource) != [])

      cond do
        not declared? ->
          []

        Sequence.commands(resource) == [] ->
          [
            {:sequence, nil,
             fn ->
               {:error,
                "no property: no verified update or destroy action without arguments to draw"}
             end}
          ]

        true ->
          [
            {:sequence, nil,
             fn -> Sequence.resource(resource, context, product: opts[:product]) end}
          ]
      end
    end

    defp laws(resource, context, opts) do
      for law <- Invariants.Info.laws(resource) do
        {law.kind, law.action,
         fn -> ActionLaws.check(resource, law, context, product: opts[:product]) end}
      end ++
        relations(resource, context, opts)
    end

    defp relations(resource, context, opts) do
      if Verification.Info.verified?(resource) do
        for law <- Verification.Info.relations(resource) do
          {kind, name} = relation(law)
          run = fn -> RelationLaws.check(resource, law, context, product: opts[:product]) end
          {kind, name, run}
        end
      else
        []
      end
    end

    defp relation(%Verification.Commutes{actions: actions}), do: {:commutes, actions}
    defp relation(%Verification.Conserves{measure: measure}), do: {:conserves, measure}

    defp attempt(run) do
      case run.() do
        {:error, why} -> {:error, why}
        _ok -> :ok
      end
    rescue
      error in ExUnit.AssertionError -> {:error, error.message}
      error -> {:error, Exception.message(error)}
    catch
      {:no_property, why} -> {:error, "no property: " <> why}
    end

    defp failure(resource, kind, nil, why), do: "#{Info.key(resource)} #{kind}: #{why}"

    defp failure(resource, kind, name, why),
      do: "#{Info.key(resource)} #{kind} #{inspect(name)}: #{why}"

    defp report(results) do
      runs = Gate.runs()

      results
      |> Enum.group_by(&elem(&1, 0))
      |> Enum.each(fn {resource, ran} ->
        names =
          Enum.map_join(ran, ", ", fn
            {_resource, kind, nil, _result} -> "#{kind}"
            {_resource, kind, name, _result} -> "#{kind} #{inspect(name)}"
          end)

        IO.puts("#{Info.key(resource)}: #{names} (up to #{runs} draws each)")
      end)
    end
  end
end
