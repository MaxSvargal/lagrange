defmodule Lagrange.Hosting.TestSupport.Migrations.AddWriteHolds do
  @moduledoc "An environment's cluster-wide write hold, for the package's suite (`hosting/FR-1958`)."

  use Ecto.Migration

  def up do
    create table(:hosting_write_holds, primary_key: false) do
      add(:environment_ref, :uuid, null: false, primary_key: true)
      add(:held_by, :text, null: false)
      add(:reason, :text)
      add(:expires_at, :utc_datetime_usec, null: false)
    end
  end

  def down do
    drop(table(:hosting_write_holds))
  end
end
