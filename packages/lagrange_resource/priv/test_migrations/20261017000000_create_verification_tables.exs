defmodule Lagrange.Resource.TestRepo.Migrations.CreateVerificationTables do
  use Ecto.Migration

  def change do
    create table(:verification_probes, primary_key: false) do
      add :id, :uuid, primary_key: true
      add :subject, :text, null: false
    end

    create table(:recorded_violations, primary_key: false) do
      add :subject, :text, null: false
      add :check, :text, null: false
    end
  end
end
