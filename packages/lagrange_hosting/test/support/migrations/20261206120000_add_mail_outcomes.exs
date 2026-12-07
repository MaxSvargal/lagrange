defmodule Lagrange.Hosting.TestSupport.Migrations.AddMailOutcomes do
  @moduledoc "The outcome of each message and text an application sent, for the package's suite (`sandbox/FR-1565`)."

  use Ecto.Migration

  def up do
    create table(:hosting_mail_outcomes, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:owner_ref, :uuid, null: false)
      add(:project_ref, :uuid, null: false)
      add(:channel, :text, null: false)
      add(:outcome, :text, null: false)
      add(:recipients, :bigint, null: false, default: 1)
      add(:reason, :text)
      add(:at, :utc_datetime_usec, null: false)
      add(:sent_at, :utc_datetime_usec)
      add(:held_message, :binary)
    end

    create index(:hosting_mail_outcomes, [:owner_ref, :id],
             name: "hosting_mail_outcomes_owner_ref_id_index"
           )

    create index(:hosting_mail_outcomes, [:project_ref, :channel, :outcome, :at],
             name: "hosting_mail_outcomes_count_index"
           )

    execute("""
    CREATE POLICY lagrange_tenant ON "hosting_mail_outcomes" USING ("owner_ref" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("owner_ref" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)
    """)
  end

  def down do
    execute("""
    DROP POLICY IF EXISTS lagrange_tenant ON "hosting_mail_outcomes"
    """)

    drop(table(:hosting_mail_outcomes))
  end
end
