defmodule Lagrange.Resource.Effects.Changes.Record do
  @moduledoc """
  Records one declared effect in the action's transaction, from an
  `after_action` (`platform/FR-021`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Info

  @impl true
  def change(changeset, opts, context) do
    effect = Info.effect(changeset.resource, Keyword.fetch!(opts, :effect))
    action = changeset.action && changeset.action.name

    Ash.Changeset.after_action(changeset, fn changeset, record ->
      record(effect, changeset, action, record, context)
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp record(effect, %Ash.Changeset{resource: resource} = changeset, action, record, context) do
    whole = whole(record, changeset, context)

    if Effects.applies?(effect, resource, whole) do
      case Effects.outbox().record(Effects.entry(effect, resource, action, whole, changeset)) do
        {:ok, _recorded_or_duplicate} -> {:ok, record}
        {:error, error} -> {:error, error}
      end
    else
      {:ok, record}
    end
  end

  defp whole(record, changeset, context) do
    missing =
      for %{name: name} <- Ash.Resource.Info.attributes(changeset.resource),
          match?(%Ash.NotLoaded{}, Map.get(record, name)),
          do: name

    if missing == [],
      do: record,
      else: Ash.load!(record, missing, Ash.Context.to_opts(context, tenant: changeset.tenant))
  end
end
