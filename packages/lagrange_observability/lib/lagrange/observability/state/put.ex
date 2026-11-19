defmodule Lagrange.Observability.State.Put do
  @moduledoc """
  The change of `State.put` (`observability/FR-020`, `FR-021`): reads the
  stored value under a lock, keeps it when the record is equal or observed
  before it, appends one `StateEvent` when it differs and publishes the
  change after the commit. An older record is dropped and counted on
  `[:lagrange, :observe, :state]` as `stale`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Observability.Live
  alias Lagrange.Observability.State
  alias Lagrange.Observability.StateEvent

  @impl true
  def change(changeset, _opts, _context) do
    at = Ash.Changeset.get_argument(changeset, :at) || DateTime.utc_now()

    changeset
    |> Ash.Changeset.force_change_attribute(:changed_at, at)
    |> Ash.Changeset.before_action(&prior/1)
    |> Ash.Changeset.after_action(&append/2)
    |> Ash.Changeset.after_transaction(&publish/2)
  end

  defp prior(changeset) do
    kind = Ash.Changeset.get_attribute(changeset, :subject_kind)
    key = Ash.Changeset.get_attribute(changeset, :subject_key)

    stored =
      State
      |> Ash.Query.filter(subject_kind == ^kind and subject_key == ^key)
      |> Ash.Query.lock(:for_update)
      |> Ash.read_one!(authorize?: false)

    changeset = Ash.Changeset.put_context(changeset, :prior, stored)

    cond do
      is_nil(stored) ->
        changeset

      DateTime.before?(Ash.Changeset.get_attribute(changeset, :changed_at), stored.changed_at) ->
        :telemetry.execute([:lagrange, :observe, :state], %{stale: 1}, %{kind: kind})
        keep(changeset, stored)

      stored.value == Ash.Changeset.get_attribute(changeset, :value) ->
        keep(changeset, stored)

      true ->
        changeset
    end
  end

  defp keep(changeset, stored) do
    changeset
    |> Ash.Changeset.force_change_attribute(:value, stored.value)
    |> Ash.Changeset.force_change_attribute(:changed_at, stored.changed_at)
    |> Ash.Changeset.force_change_attribute(:source_id, stored.source_id)
  end

  defp append(changeset, state) do
    case changeset.context[:prior] do
      %State{value: from} when from != state.value ->
        StateEvent
        |> Ash.Changeset.for_create(
          :append,
          %{
            subject_kind: state.subject_kind,
            subject_key: state.subject_key,
            from: from,
            to: state.value,
            source_id: state.source_id,
            changed_at: state.changed_at
          },
          authorize?: false
        )
        |> Ash.create!()

        {:ok, Ash.Resource.put_metadata(state, :changed_from, from)}

      _first_equal_or_stale ->
        {:ok, state}
    end
  end

  defp publish(_changeset, {:ok, %State{__metadata__: %{changed_from: from}} = state}) do
    Live.broadcast(
      Live.state_topic(state.subject_kind),
      {:state, state.subject_key, from, state.value}
    )

    {:ok, state}
  end

  defp publish(_changeset, result), do: result
end
