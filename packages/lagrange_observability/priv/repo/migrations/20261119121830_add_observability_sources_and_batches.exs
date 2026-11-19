defmodule Lagrange.Repo.Migrations.AddObservabilitySourcesAndBatches do
  @moduledoc """
  Adds the sources that report to the platform and the batches they send
  (`observability/FR-024`, `FR-015`).
  """

  use Ecto.Migration

  def up do
    create table(:observability_sources, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:name, :text, null: false)
      add(:kind, :text, null: false)
      add(:owner, :text, null: false)
      add(:token_hash, :text, null: false)
      add(:interval_seconds, :bigint, null: false, default: 10)
      add(:last_received_at, :utc_datetime_usec)
      add(:dropped_attributes, :bigint, null: false, default: 0)
      add(:unnamed_metrics, :bigint, null: false, default: 0)
      add(:revoked_at, :utc_datetime_usec)

      add(:inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
      )

      add(:updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
      )
    end

    create unique_index(:observability_sources, [:name],
             name: "observability_sources_unique_name_index"
           )

    create unique_index(:observability_sources, [:token_hash],
             name: "observability_sources_unique_token_index"
           )

    create table(:observability_batches, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:seq, :bigint, null: false)
      add(:received_at, :utc_datetime_usec, null: false)
      add(:payload, :map, null: false)
      add(:dropped_attributes, :bigint, null: false, default: 0)

      add(
        :source_id,
        references(:observability_sources,
          column: :id,
          name: "observability_batches_source_id_fkey",
          type: :uuid,
          prefix: "public",
          on_delete: :delete_all
        ),
        null: false
      )
    end

    create unique_index(:observability_batches, [:source_id, :seq],
             name: "observability_batches_once_per_sequence_index"
           )
  end

  def down do
    drop(table(:observability_batches))
    drop(table(:observability_sources))
  end
end
