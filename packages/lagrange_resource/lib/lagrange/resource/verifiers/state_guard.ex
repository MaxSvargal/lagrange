defmodule Lagrange.Resource.Verifiers.StateGuard do
  @moduledoc """
  Fails the build when a state guard and its transitions name different
  states (`agents/FR-262`).

  A guarded transition states its from-states twice: in the `state_machine`'s
  `transitions` and in the `Lagrange.Resource.Changes.RequireState` beside the
  action. This compares the two, per action:

  | The action | Outcome |
  |---|---|
  | guarded, a transition, the guard's states equal the union of its transitions' `from:` | compiles |
  | guarded, a transition, any other set | **fails**, naming the action and both sets |
  | a transition with no guard | compiles: some are deliberately atomic (`:append`) |
  | guarded and no transition | compiles: the guard protects an update that is not a transition |

  It compares as sets: order does not matter, and `:a` is `[:a]`. A
  transition's `from: :*` stands for every state: `AshStateMachine` expands
  it before verifiers run, so it arrives as a list. A transition declared for
  `action: :*` does not make an action a transition here: counting it would
  turn every guarded non-transition into one.

  It compares and never injects, and it demands no guard.

  ⚠️ **This verifier only sees resources that adopt `Lagrange.Resource`.**
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  @compile {:no_warn_undefined, AshStateMachine.Info}

  alias Lagrange.Resource.Changes.RequireState
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl) do
    # A resource with no state machine has no transitions, so nothing to compare.
    dsl
    |> Ash.Resource.Info.actions()
    |> Enum.flat_map(&disagreements(dsl, &1))
    |> case do
      [] -> :ok
      [error | _] -> {:error, error}
    end
  end

  defp disagreements(dsl, action) do
    with {:ok, guards} <- guards(dsl, action),
         [_ | _] <- guards,
         [_ | _] = transitions <- transitions(dsl, action.name) do
      from = from_states(transitions)

      for guard <- guards, MapSet.new(guard) != from do
        error(dsl, action.name, guard, from)
      end
    else
      {:error, error} -> [error]
      _ -> []
    end
  end

  # Ash runs a change's `init/1` only when a changeset is built, so a guard
  # with no usable `state:` would otherwise reach this check unvalidated.
  defp guards(dsl, action) do
    action
    |> Map.get(:changes, [])
    |> Enum.reduce_while({:ok, []}, fn
      %{change: {RequireState, opts}}, {:ok, acc} ->
        case RequireState.init(opts) do
          {:ok, opts} ->
            {:cont, {:ok, [opts |> Keyword.fetch!(:state) |> List.wrap() | acc]}}

          {:error, message} ->
            {:halt, {:error, malformed(dsl, action.name, message)}}
        end

      _other, acc ->
        {:cont, acc}
    end)
  end

  defp malformed(dsl, name, message) do
    module = Verifier.get_persisted(dsl, :module)

    DslError.exception(
      module: module,
      path: [:actions, name],
      message: "#{inspect(module)} #{inspect(name)}: #{message}"
    )
  end

  # Exactly this action's: `state_machine_transitions/2` also returns the
  # `action: :*` ones.
  defp transitions(dsl, name) do
    if Code.ensure_loaded?(AshStateMachine.Info) do
      dsl
      |> AshStateMachine.Info.state_machine_transitions()
      |> Enum.filter(&(&1.action == name))
    else
      []
    end
  end

  defp from_states(transitions),
    do: transitions |> Enum.flat_map(&List.wrap(&1.from)) |> MapSet.new()

  defp error(dsl, name, guard, from) do
    module = Verifier.get_persisted(dsl, :module)

    DslError.exception(
      module: module,
      path: [:actions, name],
      message: """
      #{inspect(module)} #{inspect(name)}: the state guard names #{states(guard)}, \
      but the transitions for #{inspect(name)} leave from #{states(from)}. \
      Make them name the same states: `Lagrange.Resource.Changes.RequireState` puts \
      the from-states into the UPDATE's own filter, so a state one names and the \
      other does not is a legal transition refused under load, or a guard \
      refusing nothing.
      """
    )
  end

  defp states(states), do: states |> Enum.sort() |> inspect()
end
