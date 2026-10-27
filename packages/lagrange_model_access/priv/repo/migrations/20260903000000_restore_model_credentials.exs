defmodule Lagrange.Repo.Migrations.RestoreModelCredentials do
  @moduledoc """
  Brings `model_credentials` back, and with it `Lagrange.ModelAccess.Credential`.

  `20260902040729_retire_schema_per_tenant_and_dead_columns.exs` dropped this
  table on the finding that nothing read it -- the delegated CLI authenticates
  itself, so the funding source had no production consumer. That finding is no
  longer true: the organization settings surface
  (`AxonnWeb.OrganizationSettingsLive`) registers, lists, rotates and revokes
  tenant-supplied keys through `Axonn.Studio`, which is the middle the retired
  table was missing.

  The shape is exactly the retirement migration's `down` -- same columns, same
  defaults, same unique index -- so a database that took the retirement and this
  restore is indistinguishable from one that took neither.
  """

  use Ecto.Migration

  def up do
    create table(:model_credentials, primary_key: false) do
      add :id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true
      add :tenant_ref, :text, null: false
      add :provider, :text, null: false
      add :secret, :text, null: false
      add :funding_source, :text, null: false
      add :status, :text, null: false, default: "active"
      add :tenant_deidentified, :boolean, null: false, default: false

      add :inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
    end

    create unique_index(:model_credentials, [:tenant_ref, :provider],
             name: "model_credentials_unique_tenant_provider_index"
           )
  end

  def down do
    drop_if_exists unique_index(:model_credentials, [:tenant_ref, :provider],
                     name: "model_credentials_unique_tenant_provider_index"
                   )

    drop_if_exists table(:model_credentials)
  end
end
