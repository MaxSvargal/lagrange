defmodule Lagrange.Resource.Changes.RequireState do
  @moduledoc """
  Puts the state a transition leaves **into the update's own filter**: the
  platform's one state guard, which every domain uses.

      change({Lagrange.Resource.Changes.RequireState, state: :open})

  `state:` is an atom or a non-empty list of atoms. On a transition it must name
  exactly the states its transitions leave from, or
  `Lagrange.Resource.Verifiers.StateGuard` fails the build.

  ⚠️ `AshStateMachine`'s `atomic/3` puts its guard in a subquery, and under
  `READ COMMITTED` an `UPDATE` blocked on a locked row re-evaluates only its
  outer qualification, so two writes out of `:open` can both commit.

  `Ash.Changeset.filter/2` puts the state in the outer qualification, so the
  row's current version decides. The loser gets `Ash.Error.Changes.StaleRecord`:
  a caller maps it like a refused transition, and an AshOban worker cancels its
  job. It filters the state machine's `state_attribute`, and on a resource
  without one `:state`, else `:status`. It does **not** replace
  `transition_state`, which gives the sequential error, nor Ash's `filter/1`,
  whose `atomic/3` answers `{:ok, _}`.
  """
  @moduledoc tier: :public
  use Ash.Resource.Change

  @compile {:no_warn_undefined, AshStateMachine.Info}

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :state) do
      {:ok, state} when is_atom(state) and not is_nil(state) ->
        {:ok, opts}

      {:ok, [_ | _] = states} ->
        if Enum.all?(states, &is_atom/1),
          do: {:ok, opts},
          else: {:error, "RequireState's `:state` list must be atoms"}

      _other ->
        {:error, "RequireState needs a `:state` to require"}
    end
  end

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.filter(changeset, predicate(state_attribute(changeset.resource), opts[:state]))
  end

  defp predicate(attribute, state) when is_atom(state), do: %{attribute => state}
  defp predicate(attribute, states) when is_list(states), do: %{attribute => [in: states]}

  @doc false
  @spec state_attribute(Ash.Resource.t()) :: atom()
  def state_attribute(resource) do
    cond do
      AshStateMachine in Spark.extensions(resource) ->
        AshStateMachine.Info.state_machine_state_attribute!(resource)

      Ash.Resource.Info.attribute(resource, :state) ->
        :state

      Ash.Resource.Info.attribute(resource, :status) ->
        :status

      true ->
        :state
    end
  end

  # ⚠️ `{:not_atomic, _}`: an atomic change sits in a subquery `READ COMMITTED`
  # does not re-check after a lock; the filter from `change/3` qualifies the
  # `UPDATE` itself. Guarded actions carry `require_atomic? false` for this.
  @impl true
  def atomic(_changeset, _opts, _context) do
    {:not_atomic,
     "the state guard must be part of the UPDATE's own filter, which only the " <>
       "non-atomic path produces -- see this module's docs"}
  end
end
