defmodule Lagrange.Resource.Changes.RequireState do
  @moduledoc """
  Puts the state a transition leaves **into the update's own filter**: the
  platform's one state guard, which every domain uses.

      change({Lagrange.Resource.Changes.RequireState, state: :open})

  `state:` is an atom or a non-empty list of atoms. On a transition it must name
  exactly the states its transitions leave from, or
  `Lagrange.Resource.Verifiers.StateGuard` fails the build.

  ## ⚠️ Why `AshStateMachine`'s own guard is not enough

  `transition_state`'s `change/3` validates the in-memory record, then issues an
  unqualified `UPDATE`. Its `atomic/3` puts the guard in a **subquery**:

      UPDATE engine_gates AS a0
         SET state = 'expired', ...
        FROM (SELECT ..., CASE WHEN NOT (sa0.state = ANY('{open}')) THEN raise ... END
                FROM engine_gates AS sa0
               WHERE sa0.id = $1) AS s1
       WHERE a0.id = s1.id

  Under `READ COMMITTED`, an `UPDATE` blocked on a locked row re-evaluates only
  its *outer* qualification when the lock releases, so two writes out of `:open`
  can both commit. An update that is not a state machine transition has the
  same statement shape. The races are real: a gate decided as it expires; two
  resumers of one paused row, each launching its own work; two cancellations,
  each running a full teardown.

  ## What this adds

  `Ash.Changeset.filter/2` puts the state in the outer qualification, so the
  row's *current* version decides. The loser gets `Ash.Error.Changes.StaleRecord`:
  a caller maps it like a refused transition, and an AshOban worker
  cancels its job. It filters the state machine's `state_attribute`, and on
  a resource without one `:state`, else `:status`. It does **not** replace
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

  # A **list**: a cancel may leave any of several states.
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

  # ⚠️ `{:not_atomic, _}`: the atomic path is the *less* safe one here. An atomic
  # change is an expression Ash puts in the subquery, which `READ COMMITTED` does
  # not re-check after a row lock releases.
  #
  # `Ash.Changeset.filter/2` in `change/3` becomes the `UPDATE`'s own qualification,
  # which is re-checked, so the second writer fails with `StaleRecord` instead of
  # overwriting the first. Guarded actions carry `require_atomic? false`
  # **because** of this, the reverse of that option's usual reading here.
  @impl true
  def atomic(_changeset, _opts, _context) do
    {:not_atomic,
     "the state guard must be part of the UPDATE's own filter, which only the " <>
       "non-atomic path produces -- see this module's docs"}
  end
end
