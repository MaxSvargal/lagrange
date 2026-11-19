defmodule Lagrange.Repo.Migrations.KeepStateAndItsEvents do
  @moduledoc """
  Adds the current state of observed subjects and the events of its changes
  (`observability/FR-020`).
  """

  use Ecto.Migration

  def up do
    create table(:observability_state_events, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:subject_kind, :text, null: false)
      add(:subject_key, :text, null: false)
      add(:from, :map)
      add(:to, :map, null: false)
      add(:source_id, :uuid)
      add(:changed_at, :utc_datetime_usec, null: false)
    end

    create index(:observability_state_events, [:subject_kind, :subject_key, :changed_at])

    create table(:observability_states, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:subject_kind, :text, null: false)
      add(:subject_key, :text, null: false)
      add(:value, :map, null: false)
      add(:source_id, :uuid)
      add(:changed_at, :utc_datetime_usec, null: false)
    end

    create unique_index(:observability_states, [:subject_kind, :subject_key],
             name: "observability_states_per_subject_index"
           )
  end

  def down do
    drop_if_exists(
      unique_index(:observability_states, [:subject_kind, :subject_key],
        name: "observability_states_per_subject_index"
      )
    )

    drop(table(:observability_states))

    drop_if_exists(index(:observability_state_events, [:subject_kind, :subject_key, :changed_at]))

    drop(table(:observability_state_events))
  end
end
