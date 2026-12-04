if Mix.env() == :test do
  defmodule Lagrange.Examples.Verifiers.Paths do
    @moduledoc """
    Refuses a companion at compile unless its subject is a real declaration
    and every path has an example: each declared outcome, `:other_tenant` on
    a tenant-isolated resource, `:operator` on an operator-access one, a
    branch's arms and `else` target, and `:compensated` on a compensable step, and
    that every named state is declared (`verification/FR-001`,
    `verification/FR-002`, `verification/FR-012`).
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Info, Runner, Step}
    alias Lagrange.Resource.Verification

    @compile {:no_warn_undefined, Step}

    @doc false
    @spec verify!({module(), atom()} | module(), [map()], Macro.Env.t()) :: :ok
    def verify!(subject, examples, env) do
      case problems(subject, examples) do
        [] ->
          :ok

        problems ->
          raise CompileError,
            file: env.file,
            line: env.line,
            description: "#{Info.key(subject)}: " <> Enum.join(problems, "; ")
      end
    end

    @doc false
    @spec problems({module(), atom()} | module(), [map()]) :: [String.t()]
    def problems({module, name}, examples) do
      case compiled(module) do
        {:error, problem} -> [problem]
        :ok -> declaration_problems(module, name, examples)
      end
    end

    def problems(module, examples) do
      if Runner.flow?(module) do
        for %{name: name} = example <- examples, !Map.get(example, :steps?) do
          "example #{inspect(name)} on flow #{inspect(module)} has no steps"
        end
      else
        [
          "for: names #{inspect(module)}, which is not a {Resource, :action} or {Flow, :step} pair"
        ]
      end
    end

    defp declaration_problems(module, name, examples) do
      paths =
        if Runner.flow?(module),
          do: step_problems(module, name, examples),
          else: action_problems(module, name, examples)

      paths ++ state_problems(module, examples)
    end

    defp state_problems(subject, examples) do
      for %{name: name, states: states} = example <- examples,
          not Map.has_key?(example, :derived),
          {resource, state} <- states,
          resource = resource || subject,
          Ash.Resource.Info.resource?(resource),
          Verification.Info.state(resource, state) == nil do
        declared =
          resource |> Verification.Info.states() |> Enum.map_join(", ", &inspect(&1.name))

        "example #{inspect(name)} names state #{inspect(state)}, " <>
          "which #{inspect(resource)} does not declare (#{declared})"
      end
    end

    defp step_problems(flow, name, examples) do
      case Step.fetch(flow, name) do
        {:ok, step} ->
          covered =
            for example <- examples,
                !Map.get(example, :steps?),
                into: MapSet.new(),
                do: example.outcome

          for {kind, path} <- Step.paths(step), path not in covered do
            case kind do
              :arm -> "arm #{inspect(path)} of #{step.kind} #{inspect(name)} has no example"
              :outcome -> "outcome #{inspect(path)} has no example"
            end
          end

        :error ->
          ["for: names #{inspect(name)}, which is not a step of #{inspect(flow)}"]
      end
    end

    defp action_problems(resource, name, examples) do
      with :ok <- resource(resource),
           {:ok, action} <- action(resource, name) do
        missing_outcomes(resource, name, examples) ++
          missing_actors(resource, examples) ++ missing_on(action, examples)
      else
        {:error, problem} -> [problem]
      end
    end

    defp compiled(module) do
      case Code.ensure_compiled(module) do
        {:module, _} ->
          :ok

        {:error, reason} ->
          {:error, "for: names #{inspect(module)}, which does not compile (#{reason})"}
      end
    end

    defp resource(module) do
      if Ash.Resource.Info.resource?(module),
        do: :ok,
        else: {:error, "for: names #{inspect(module)}, which is not an Ash resource"}
    end

    defp action(resource, name) do
      case Ash.Resource.Info.action(resource, name) do
        nil ->
          {:error, "for: names #{inspect(name)}, which is not an action of #{inspect(resource)}"}

        action ->
          {:ok, action}
      end
    end

    defp missing_outcomes(resource, name, examples) do
      declared =
        if Verification.Info.verified?(resource), do: Verification.Info.outcomes(resource, name)

      covered = MapSet.new(examples, & &1.outcome)

      for outcome <- List.wrap(declared), outcome not in covered do
        "outcome #{inspect(outcome)} has no example"
      end
    end

    defp missing_actors(resource, examples) do
      actors = MapSet.new(examples, & &1.actor)
      extensions = Spark.extensions(resource)

      required =
        [
          {:other_tenant, Lagrange.Resource in extensions and isolated?(resource)},
          {:operator, Lagrange.Resource.OperatorAccess in extensions}
        ]

      for {actor, true} <- required, actor not in actors do
        "actor #{inspect(actor)} has no example"
      end
    end

    defp isolated?(resource),
      do: Lagrange.Resource.Info.tenant_isolation_isolated?(resource) == true

    defp missing_on(%{type: type}, examples) when type in [:update, :destroy] do
      for %{on: nil, name: name} <- examples do
        "example #{inspect(name)} runs #{type} on no record: name a given record with on"
      end
    end

    defp missing_on(_action, _examples), do: []
  end
end
