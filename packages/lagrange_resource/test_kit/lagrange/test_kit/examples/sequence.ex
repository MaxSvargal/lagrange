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

    alias Lagrange.Examples.{Derive, Generator, Given, Info, Product, Properties, Runner}
    alias Lagrange.Resource.Verification

    @typedoc """
    `init` starts a draw's model and system from its `start`; `model` answers
    a command's expected result and next model; `run` its actual result and
    next system; `invariant` is `:ok` or why the pair disagrees; the optional
    `moved` is `:ok` or why a step's move from one system to the next is
    not declared.
    """
    @type spec :: %{
            optional(:moved) => (term(), term() -> :ok | {:error, String.t()}),
            required(:init) => (term() -> {term(), term()}),
            required(:model) => (term(), term() -> {term(), term()}),
            required(:run) => (term(), term() -> {term(), term()}),
            required(:invariant) => (term(), term() -> :ok | {:error, String.t()})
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
        {actual, next} = spec.run.(system, command)

        cond do
          (moved = moved(spec, system, next)) != :ok ->
            {:error, why} = moved
            {:halt, {:error, "step #{step}, #{inspect(command)}: #{why}"}}

          actual != expected ->
            {:halt,
             {:error,
              "step #{step}, #{inspect(command)}: the model answers #{inspect(expected)}, the system #{inspect(actual)}"}}

          (check = spec.invariant.(model, next)) != :ok ->
            {:error, why} = check
            {:halt, {:error, "after step #{step}, #{inspect(command)}: #{why}"}}

          true ->
            {:cont, {:ok, model, next}}
        end
      end)
      |> case do
        {:ok, _model, _system} -> :ok
        error -> error
      end
    end

    defp moved(%{moved: moved}, system, next), do: moved.(system, next)
    defp moved(_spec, _system, _next), do: :ok

    defp reproduce(%{start: start, commands: commands}) do
      "Start: #{inspect(start, limit: :infinity)}\nCommands: #{inspect(commands, limit: :infinity)}"
    end

    @doc """
    The sequence property of `resource`: a row drawn from its generator as a
    member of a fresh tenant, then its verified update and destroy actions in
    any order. Each step's outcome is the one `Derive.expected/3` gives, and
    the stored row keeps the model's state after it. A state the transition
    table does not reach from the initial states fails at once, with no draws
    (`verification/FR-1238/S1`); a step that moves the stored row between two
    states the table does not link fails naming the pair (`S2`). Before the
    draws, one path to each reachable state runs, so coverage does not hang
    on the profile's count. `product:` names the product over the configured
    one.
    """
    @spec resource(module(), map(), keyword()) :: :ok
    def resource(resource, context, opts \\ []) do
      key = Info.key(resource) <> "/sequence"
      reachable!(resource, key)
      product = Keyword.get_lazy(opts, :product, &Product.impl/0)
      built = Given.base(:member, product)
      pinned = Given.references(resource, built.tenant, product)
      actions = commands(resource)

      states =
        Enum.uniq(
          for {_action, from} <- transitions(resource), {attribute, _} <- from, do: attribute
        )

      spec = %{
        init: fn row ->
          {row, Given.seed(resource, Generator.unique(row, resource), built.tenant, product)}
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
              {:ok,
               if(match?(%{type: :destroy}, Ash.Resource.Info.action(resource, action)),
                 do: record,
                 else: updated
               )}

            refused ->
              {refused, record}
          end
        end,
        invariant: fn row, record -> stored(resource, row, record, states) end,
        moved: fn before, record -> declared_move(resource, before, record) end
      }

      paths!(resource, key, spec, Generator.row(resource, pinned), actions)

      check(
        key,
        Generator.row(resource, pinned),
        StreamData.member_of(actions),
        context,
        spec
      )
    end

    @doc """
    The state machine of `resource` as `{attribute, initial, declared,
    edges}`, `edges` a list of `{action, from, to}` with `:*` spelled out;
    nil without `AshStateMachine`.
    """
    @spec machine(module()) :: {atom(), [atom()], [atom()], [{atom(), atom(), atom()}]} | nil
    def machine(resource) do
      if AshStateMachine in Spark.extensions(resource) do
        attribute = AshStateMachine.Info.state_machine_state_attribute!(resource)
        all = AshStateMachine.Info.state_machine_all_states(resource)
        initial = List.wrap(AshStateMachine.Info.state_machine_initial_states!(resource))

        deprecated = List.wrap(AshStateMachine.Info.state_machine_deprecated_states!(resource))

        spell = fn
          :* -> all
          states -> List.wrap(states)
        end

        edges =
          for %{action: action, from: from, to: to} <-
                AshStateMachine.Info.state_machine_transitions(resource),
              from <- spell.(from),
              to <- spell.(to),
              do: {action, from, to}

        {attribute, initial, all -- deprecated, edges}
      end
    end

    @doc """
    The states of `resource`'s machine reached from its initial states, each
    with the shortest list of actions that reaches it from one of them.
    """
    @spec walk(module()) :: %{atom() => {atom(), [atom()]}}
    def walk(resource) do
      case machine(resource) do
        nil ->
          %{}

        {_attribute, initial, _declared, edges} ->
          seen = Map.new(initial, &{&1, {&1, []}})
          bfs(initial, seen, edges)
      end
    end

    defp bfs([], seen, _edges), do: seen

    defp bfs(queue, seen, edges) do
      {seen, next} =
        Enum.reduce(queue, {seen, []}, fn state, acc ->
          Enum.reduce(edges, acc, fn
            {action, ^state, to}, {seen, next} when not is_map_key(seen, to) ->
              {start, path} = Map.fetch!(seen, state)
              {Map.put(seen, to, {start, path ++ [action]}), [to | next]}

            _edge, acc ->
              acc
          end)
        end)

      bfs(Enum.reverse(next), seen, edges)
    end

    defp reachable!(resource, key) do
      with {_attribute, _initial, declared, _edges} <- machine(resource) do
        reached = walk(resource)

        case Enum.reject(declared, &Map.has_key?(reached, &1)) do
          [] ->
            :ok

          unreachable ->
            raise ExUnit.AssertionError,
              message:
                "#{key}: #{Enum.map_join(unreachable, ", ", &inspect/1)} unreachable: " <>
                  "no transition leads there from the initial states " <>
                  inspect(elem(machine(resource), 1))
        end
      end
    end

    defp declared_move(resource, before, record) do
      with {attribute, _initial, _declared, edges} <- machine(resource),
           {:ok, stored} <- Ash.get(resource, record.id, authorize?: false),
           from = Map.get(before, attribute),
           to = Map.get(stored, attribute),
           true <- from != to,
           false <- Enum.any?(edges, &match?({_action, ^from, ^to}, &1)) do
        {:error,
         "the row moved from #{inspect(from)} to #{inspect(to)}, a pair the transition table does not link"}
      else
        _declared -> :ok
      end
    end

    defp paths!(resource, key, spec, rows, actions) do
      with {attribute, _initial, _declared, _edges} <- machine(resource) do
        for {state, {start, path}} <- walk(resource),
            path != [],
            Enum.all?(path, &(&1 in actions)) do
          [row] = Enum.take(rows, 1)

          case run(spec, %{start: Map.put(row, attribute, start), commands: path}) do
            :ok ->
              :ok

            {:error, why} ->
              raise ExUnit.AssertionError,
                message:
                  "#{key}: the path #{inspect(path)} from #{inspect(start)} to #{inspect(state)}: #{why}"
          end
        end
      end

      :ok
    end

    defp commands(resource) do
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
