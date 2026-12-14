defmodule Lagrange.Repo.Migrations.KeepEventsAsRows do
  @moduledoc """
  Adds the event rows ingest writes once per source and event id (`observability/FR-025`).
  It was 20261203120000, a version Reelsberry's own migration also holds, so it
  creates only what a repo that ran it then lacks.
  """

  use Ecto.Migration

  def up do
    create_if_not_exists table(:observability_events, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:event_id, :text, null: false)
      add(:kind, :text, null: false)
      add(:at, :utc_datetime_usec, null: false)
      add(:estimated, :boolean, null: false, default: false)
      add(:repo, :text)
      add(:change, :text)
      add(:task, :text)
      add(:lane, :text)
      add(:account, :text)
      add(:data, :map, null: false, default: %{})
      add(:envelope, :map, null: false, default: %{})
      add(:seq, :bigint, null: false)

      add(
        :source_id,
        references(:observability_sources,
          column: :id,
          name: "observability_events_source_id_fkey",
          type: :uuid,
          on_delete: :delete_all
        ),
        null: false
      )
    end

    create_if_not_exists(
      unique_index(:observability_events, [:source_id, :event_id],
        name: "observability_events_once_per_event_index"
      )
    )

    create_if_not_exists(
      index(:observability_events, [:kind, :at], name: "observability_events_kind_at_index")
    )

    create_if_not_exists(
      index(:observability_events, [:repo, :kind, :at],
        name: "observability_events_repo_kind_at_index"
      )
    )
  end

  def down do
    drop_if_exists(
      index(:observability_events, [:repo, :kind, :at],
        name: "observability_events_repo_kind_at_index"
      )
    )

    drop_if_exists(
      index(:observability_events, [:kind, :at], name: "observability_events_kind_at_index")
    )

    drop_if_exists(
      unique_index(:observability_events, [:source_id, :event_id],
        name: "observability_events_once_per_event_index"
      )
    )

    drop(constraint(:observability_events, "observability_events_source_id_fkey"))
    drop(table(:observability_events))
  end
end
