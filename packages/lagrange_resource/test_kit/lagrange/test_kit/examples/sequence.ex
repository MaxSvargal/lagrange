if Mix.env() == :test do
  defmodule Lagrange.Examples.Sequence do
    @moduledoc """
    Sequence properties (`verification/FR-018`): a drawn list of commands run
    on the system and on a model side by side, each step's result compared
    with the model's and the invariant checked after every step. `resource/2`
    derives one from a resource's declarations: its update and destroy
    actions as commands, `Lagrange.Examples.Derive`'s transition table as the
    model and the stored row as the invariant's witness.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Derive, Generator, Given, Info, Properties, Runner}
    alias Lagrange.Resource.Verification

    @typedoc """
    `init` starts a draw's model and system from its `start`; `model` answers
    a command's expected result and next model; `run` its actual result and
    next system; `invariant` is `:ok` or why the pair disagrees.
    """
    @type spec :: %{
            init: (term() -> {term(), term()}),
            model: (term(), term() -> {term(), term()}),
            run: (term(), term() -> {term(), term()}),
            invariant: (term(), term() -> :ok | {:error, String.t()})
          }

    @doc """
    Checks `spec` on draws of `%{start: start, commands: [command]}` under the
    property profile, a failure naming `key`, the seed and the shrunk commands.
    """
    @spec check(String.t(), StreamData.t(term()), StreamData.t(term()), map(), spec()) :: :ok
    def check(key, start, command, context, spec) do
      draws =
        StreamData.fixed_map(%{
          start: start,
          commands: StreamData.list_of(command, max_length: 8)
        })

      Properties.check(key, draws, context, &reproduce/1, &run(spec, &1))
    end

    defp run(spec, %{start: start, commands: commands}) do
      {model, system} = spec.init.(start)

      commands
      |> Enum.with_index(1)
      |> Enum.reduce_while({:ok, model, system}, fn {command, step}, {:ok, model, system} ->
        {expected, model} = spec.model.(model, command)
        {actual, system} = spec.run.(system, command)

        cond do
          actual != expected ->
            {:halt,
             {:error,
              "step #{step}, #{inspect(command)}: the model answers #{inspect(expected)}, the system #{inspect(actual)}"}}

          (check = spec.invariant.(model, system)) != :ok ->
            {:error, why} = check
            {:halt, {:error, "after step #{step}, #{inspect(command)}: #{why}"}}

          true ->
            {:cont, {:ok, model, system}}
        end
      end)
      |> case do
        {:ok, _model, _system} -> :ok
        error -> error
      end
    end

    defp reproduce(%{start: start, commands: commands}) do
      "Start: #{inspect(start, limit: :infinity)}\nCommands: #{inspect(commands, limit: :infinity)}"
    end

    @doc """
    The sequence property of `resource`: a row drawn from its generator as a
    member of a fresh tenant, then its verified update and destroy actions in
    any order. Each step's outcome is the one `Derive.expected/3` gives, and
    the stored row keeps the model's state after it.
    """
    @spec resource(module(), map(), keyword()) :: :ok
    def resource(resource, context, opts \\ []) do
      key = Info.key(resource) <> "/sequence"
      machine = machine(resource)
      reached = unreachable!(key, machine)
      built = Given.base(:member, opts[:product])
      pinned = Given.references(resource, built.tenant)
      actions = commands(resource)

      states =
        Enum.uniq(
          for {_action, from} <- transitions(resource), {attribute, _} <- from, do: attribute
        )

      spec = %{
        init: fn row ->
          {row, Given.seed(resource, Generator.unique(row, resource), built.tenant)}
        end,
        model: fn row, action ->
          case Derive.expected(resource, action, row) do
            :ok -> {:ok, Derive.next(resource, action, row)}
            refused -> {refused, row}
          end
        end,
        run: fn record, action ->
          example = %{key: Info.key({resource, action}, :sequence), on: :row, values: %{}}

          case Runner.action(resource, action, example, Map.put(built, :row, record)) do
            {:ok, updated} ->
              undeclared!(machine, action, record, updated)

              {:ok,
               if(match?(%{type: :destroy}, Ash.Resource.Info.action(resource, action)),
                 do: record,
                 else: updated
               )}

            refused ->
              {refused, record}
          end
        end,
        invariant: fn row, record -> stored(resource, row, record, states) end
      }

      walk!(key, machine, reached, actions, Generator.row(resource, pinned), spec)
      check(key, Generator.row(resource, pinned), StreamData.member_of(actions), context, spec)
    end

    # The state machine of `resource` as edges `{from, action, to}`, wildcards
    # expanded, or nil (`verification/FR-1238`).
    defp machine(resource) do
      if AshStateMachine in Spark.extensions(resource) do
        states = AshStateMachine.Info.state_machine_all_states(resource)
        expand = fn state -> if state == :*, do: states, else: [state] end

        edges =
          for transition <- AshStateMachine.Info.state_machine_transitions(resource),
              from <- Enum.flat_map(List.wrap(transition.from), expand),
              to <- Enum.flat_map(List.wrap(transition.to), expand),
              uniq: true,
              do: {from, transition.action, to}

        %{
          attribute: AshStateMachine.Info.state_machine_state_attribute!(resource),
          initial: AshStateMachine.Info.state_machine_initial_states!(resource),
          states: states,
          edges: edges
        }
      end
    end

    # A breadth-first walk from the initial states: each state reached, with
    # the start and the actions of one shortest path to it. Raises naming a
    # declared state no path reaches.
    defp unreachable!(_key, nil), do: %{}

    defp unreachable!(key, machine) do
      start = Map.new(machine.initial, &{&1, {&1, []}})
      reached = walk(machine.edges, Map.keys(start), start)

      case machine.states -- Map.keys(reached) do
        [] ->
          reached

        unreachable ->
          raise ExUnit.AssertionError,
            message:
              "#{key}: #{Enum.map_join(unreachable, ", ", &inspect/1)} declared, yet unreachable " <>
                "from the initial states #{inspect(machine.initial)}"
      end
    end

    defp walk(_edges, [], reached), do: reached

    defp walk(edges, frontier, reached) do
      {next, reached} =
        for state <- frontier,
            {^state, action, to} <- edges,
            reduce: {[], reached} do
          {next, reached} ->
            if Map.has_key?(reached, to) do
              {next, reached}
            else
              {start, path} = Map.fetch!(reached, state)
              {[to | next], Map.put(reached, to, {start, path ++ [action]})}
            end
        end

      walk(edges, Enum.reverse(next), reached)
    end

    defp undeclared!(nil, _action, _before, _after), do: :ok

    defp undeclared!(%{attribute: attribute, edges: edges}, action, before, after_row) do
      {from, to} = {Map.get(before, attribute), Map.get(after_row, attribute)}

      if from != to and not Enum.any?(edges, &match?({^from, _action, ^to}, &1)) do
        raise ExUnit.AssertionError,
          message:
            "#{inspect(action)} moved #{attribute} from #{inspect(from)} to #{inspect(to)}, " <>
              "a pair the transition table does not link"
      end

      :ok
    end

    # One run of each walked path whose actions are all commands, so every
    # reachable state is visited whatever the profile's count.
    defp walk!(_key, nil, _reached, _actions, _rows, _spec), do: :ok

    defp walk!(key, machine, reached, actions, rows, spec) do
      row = rows |> StreamData.seeded(0) |> Enum.at(0)

      for {state, {start, path}} <- reached, path != [], Enum.all?(path, &(&1 in actions)) do
        draw = %{start: Map.put(row, machine.attribute, start), commands: path}

        case run(spec, draw) do
          :ok ->
            :ok

          {:error, why} ->
            raise ExUnit.AssertionError,
              message: "#{key}: the walk to #{inspect(state)} (#{inspect(path)}): #{why}"
        end
      end

      :ok
    end

    @doc false
    @spec commands(module()) :: [atom()]
    def commands(resource) do
      for %{action: name} <- Verification.Info.outcomes(resource),
          %{type: type} = Ash.Resource.Info.action(resource, name),
          type in [:update, :destroy],
          Map.get(Ash.Resource.Info.action(resource, name), :arguments, []) == [],
          do: name
    end

    defp transitions(resource) do
      for name <- commands(resource), do: {name, Derive.allowed(resource, name)}
    end

    defp stored(resource, row, record, states) do
      case {row, Ash.get(resource, record.id, authorize?: false)} do
        {{:gone, _row}, {:error, _not_found}} ->
          :ok

        {{:gone, _row}, {:ok, _stored}} ->
          {:error, "the model deleted the row, the store still holds it"}

        {_row, {:error, error}} ->
          {:error, "the model holds the row, the store answers #{inspect(error)}"}

        {row, {:ok, stored}} ->
          Enum.find_value(states, :ok, fn attribute ->
            if Map.get(stored, attribute) != Map.get(row, attribute),
              do:
                {:error,
                 "#{attribute} is #{inspect(Map.get(stored, attribute))}, the model's #{inspect(Map.get(row, attribute))}"}
          end)
      end
    end
  end
end
