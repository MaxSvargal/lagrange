defmodule Lagrange.Repo.Migrations.KeepBatchesByDayAndRollUpHours do
  @moduledoc """
  Partitions the batches by day of `seq` with a default partition and a BRIN
  index on `seq` (`observability/FR-017`), and adds the hour rollups and the
  gauge's min and max (`observability/FR-018`).
  """

  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  @contraction true

  def up do
    rename(table(:observability_batches), to: table(:observability_batches_unpartitioned))

    execute(
      "ALTER INDEX observability_batches_once_per_sequence_index RENAME TO observability_batches_unpartitioned_once_index"
    )

    execute(
      "ALTER TABLE observability_batches_unpartitioned RENAME CONSTRAINT observability_batches_pkey TO observability_batches_unpartitioned_pkey"
    )

    execute(
      "ALTER TABLE observability_batches_unpartitioned RENAME CONSTRAINT observability_batches_source_id_fkey TO observability_batches_unpartitioned_source_id_fkey"
    )

    create table(:observability_batches,
             primary_key: false,
             options: "PARTITION BY RANGE (seq)"
           ) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:seq, :bigint, null: false, primary_key: true)
      add(:received_at, :utc_datetime_usec, null: false)
      add(:payload, :map, null: false)
      add(:dropped_attributes, :bigint, null: false, default: 0)
      add(:folded_at, :utc_datetime_usec)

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

    execute(
      "CREATE TABLE observability_batches_default PARTITION OF observability_batches DEFAULT"
    )

    create unique_index(:observability_batches, [:source_id, :seq],
             name: "observability_batches_once_per_sequence_index"
           )

    create index(:observability_batches, [:seq],
             name: "observability_batches_seq_brin_index",
             using: "BRIN"
           )

    execute("""
    INSERT INTO observability_batches (id, seq, received_at, payload, dropped_attributes, source_id)
    SELECT id, seq, received_at, payload, dropped_attributes, source_id
    FROM observability_batches_unpartitioned
    """)

    drop(table(:observability_batches_unpartitioned))

    create table(:observability_hour_rollups, primary_key: false) do
      add(:metric, :text, null: false, primary_key: true)
      add(:hour, :utc_datetime, null: false, primary_key: true)
      add(:node, :text, null: false, primary_key: true)
      add(:tags_key, :text, null: false, default: "", primary_key: true)
      add(:tags, :map, null: false, default: %{})
      add(:kind, :text, null: false)
      add(:count, :bigint, null: false, default: 0)
      add(:value, :float)
      add(:min, :float)
      add(:max, :float)
    end

    create unique_index(:observability_hour_rollups, [:metric, :hour, :node, :tags_key],
             name: "observability_hour_rollups_per_hour_index"
           )

    alter table(:observability_rollups) do
      add(:min, :float)
      add(:max, :float)
    end
  end

  def down do
    alter table(:observability_rollups) do
      remove(:max)
      remove(:min)
    end

    drop(table(:observability_hour_rollups))

    create table(:observability_batches_unpartitioned, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:seq, :bigint, null: false)
      add(:received_at, :utc_datetime_usec, null: false)
      add(:payload, :map, null: false)
      add(:dropped_attributes, :bigint, null: false, default: 0)

      add(:source_id, references(:observability_sources, type: :uuid, on_delete: :delete_all),
        null: false
      )
    end

    execute("""
    INSERT INTO observability_batches_unpartitioned (id, seq, received_at, payload, dropped_attributes, source_id)
    SELECT id, seq, received_at, payload, dropped_attributes, source_id FROM observability_batches
    """)

    drop(table(:observability_batches))
    rename(table(:observability_batches_unpartitioned), to: table(:observability_batches))

    execute(
      "ALTER TABLE observability_batches RENAME CONSTRAINT observability_batches_unpartitioned_pkey TO observability_batches_pkey"
    )

    execute(
      "ALTER TABLE observability_batches RENAME CONSTRAINT observability_batches_unpartitioned_source_id_fkey TO observability_batches_source_id_fkey"
    )

    create unique_index(:observability_batches, [:source_id, :seq],
             name: "observability_batches_once_per_sequence_index"
           )
  end
end
