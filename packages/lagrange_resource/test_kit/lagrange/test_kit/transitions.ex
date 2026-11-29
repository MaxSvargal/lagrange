if Mix.env() == :test do
  defmodule Lagrange.Resource.Test.Transitions do
    @moduledoc """
    One-winner races derived from the `RequireState` guards of a resource
    (`testing/FR-038/S1`).

        use Lagrange.Resource.Test.Transitions,
          resource: MyResource,
          callers: 8,
          seed: {MySeeds, :seed},
          inputs: %{stop: %{reason: "race"}}

    defines one test per guarded action that leaves the state it requires,
    named with the action; one that keeps it, an amend, has no single winner. `seed` is
    called with the resource and a keyword of the state attribute and state,
    and returns a row in that state; without one the row is from Ash.Seed.
    `inputs` maps an action to its inputs.
    """
    @moduledoc tier: :public

    alias Lagrange.Resource.Changes.RequireState

    @type result :: %{
            resource: module(),
            action: atom(),
            ok: [Ash.Resource.record()],
            refused: [Exception.t()],
            other: [term()]
          }

    defmacro __using__(opts) do
      resource = Macro.expand(Keyword.fetch!(opts, :resource), __CALLER__)

      for {action, states} <- guarded(resource) do
        quote do
          test unquote("one winner: #{inspect(action)} from #{inspect(states)}") do
            result =
              Lagrange.Resource.Test.Transitions.race(
                unquote(resource),
                unquote(action),
                unquote(opts)
              )

            assert Lagrange.Resource.Test.Transitions.one_winner(result, unquote(states)) == :ok
          end
        end
      end
    end

    @doc "Each action `resource` guards with `RequireState` and that writes the state, with the states it requires."
    @spec guarded(module()) :: [{atom(), [atom()]}]
    def guarded(resource) do
      attribute = RequireState.state_attribute(resource)

      for %{type: :update, name: name, changes: changes} <- Ash.Resource.Info.actions(resource),
          states <- [required(changes)],
          states != [],
          Enum.any?(changes, &writes?(&1, attribute)) do
        {name, states}
      end
    end

    defp writes?(%Ash.Resource.Change{change: {module, opts}}, attribute) do
      case module do
        AshStateMachine.BuiltinChanges.TransitionState -> true
        Ash.Resource.Change.SetAttribute -> opts[:attribute] == attribute
        Ash.Resource.Change.Atomic -> opts[:attribute] == attribute
        _other -> false
      end
    end

    defp writes?(_change, _attribute), do: false

    defp required(changes) do
      Enum.flat_map(changes, fn
        %Ash.Resource.Change{change: {RequireState, opts}} -> List.wrap(opts[:state])
        _other -> []
      end)
    end

    @doc "`race/3` with the defaults."
    @spec race(module(), atom()) :: result()
    def race(resource, action), do: race(resource, action, [])

    @doc """
    Runs `callers:` (8) concurrent callers of `action` on one row seeded in
    the first guarded state, or the first of `from:`, and sorts their answers.
    """
    @spec race(module(), atom(), keyword()) :: result()
    def race(resource, action, opts) do
      callers = Keyword.get(opts, :callers, 8)
      from = Keyword.get_lazy(opts, :from, fn -> Keyword.fetch!(guarded(resource), action) end)
      record = seed(resource, opts[:seed], [{RequireState.state_attribute(resource), hd(from)}])
      inputs = Map.get(Map.new(Keyword.get(opts, :inputs, %{})), action, %{})

      answers =
        1..callers
        |> Task.async_stream(
          fn _caller ->
            record
            |> Ash.Changeset.for_update(action, inputs, authorize?: false)
            |> Ash.update(authorize?: false)
          end,
          max_concurrency: callers,
          timeout: 60_000
        )
        |> Enum.map(fn {:ok, answer} -> answer end)

      %{
        resource: resource,
        action: action,
        ok: for({:ok, row} <- answers, do: row),
        refused: for({:error, error} <- answers, stale?(error), do: error),
        other: Enum.reject(answers, &(match?({:ok, _}, &1) or refused?(&1)))
      }
    end

    defp refused?({:error, error}), do: stale?(error)
    defp refused?(_answer), do: false

    defp stale?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &stale?/1)
    defp stale?(%Ash.Error.Changes.StaleRecord{}), do: true
    defp stale?(_error), do: false

    defp seed(resource, nil, attributes), do: Ash.Seed.seed!(resource, Map.new(attributes))

    defp seed(resource, {module, function}, attributes),
      do: apply(module, function, [resource, attributes])

    defp seed(resource, seed, attributes) when is_function(seed, 2),
      do: seed.(resource, attributes)

    @doc """
    `:ok` when one caller succeeded and every other was refused naming one of
    `states`; otherwise an error naming the action.
    """
    @spec one_winner(result(), [atom()]) :: :ok | {:error, String.t()}
    def one_winner(%{ok: ok, refused: refused, other: other} = result, states) do
      named? = Enum.all?(refused, &names_a_state?(&1, states))

      if length(ok) == 1 and other == [] and named? do
        :ok
      else
        {:error,
         "#{inspect(result.resource)}.#{result.action} from #{inspect(states)}: " <>
           "#{length(ok)} callers succeeded, #{length(refused)} were refused, " <>
           "#{length(other)} failed otherwise#{unnamed(named?)}: #{inspect(other, limit: 3)}"}
      end
    end

    defp names_a_state?(error, states),
      do: Enum.any?(states, &(Exception.message(error) =~ inspect(&1)))

    defp unnamed(true), do: ""
    defp unnamed(false), do: ", and a refusal does not name the state"
  end
end
