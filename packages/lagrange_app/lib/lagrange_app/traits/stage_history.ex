defmodule LagrangeApp.Traits.StageHistory do
  @moduledoc """
  Records each move of a stage field as a row of its history entity, with
  when it happened and who made it (`design/FR-372`).
  """

  use Ash.Resource.Change

  @owners [:visitor_id, :user_id, :organization_id]

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, opts, context), do: recorded(changeset, opts, context)

  @impl true
  def atomic(changeset, opts, context), do: {:ok, recorded(changeset, opts, context)}

  defp recorded(changeset, opts, context) do
    field = Keyword.fetch!(opts, :field)

    Ash.Changeset.after_action(changeset, fn changeset, record ->
      before = Map.get(changeset.data, field)
      now = Map.get(record, field)

      if before != now,
        do: moved!(opts, record, before, now, context.actor, changeset.tenant)

      {:ok, record}
    end)
  end

  defp moved!(opts, record, before, now, actor, tenant) do
    history = Keyword.fetch!(opts, :history)

    move = %{
      Keyword.fetch!(opts, :link) => record.id,
      from_stage: shown(before),
      to_stage: shown(now),
      moved_by: LagrangeApp.Traits.by(actor),
      moved_at: DateTime.utc_now()
    }

    owned =
      for key <- @owners,
          Ash.Resource.Info.attribute(history, key),
          value = Map.get(record, key),
          into: move,
          do: {key, value}

    Ash.Seed.seed!(history, owned, tenant: tenant)
  end

  defp shown(nil), do: nil
  defp shown(value), do: to_string(value)
end
