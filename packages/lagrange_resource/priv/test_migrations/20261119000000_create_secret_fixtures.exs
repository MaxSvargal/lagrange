defmodule Lagrange.Resource.TestRepo.Migrations.CreateSecretFixtures do
  use Ecto.Migration

  def change do
    create table(:secret_fixtures, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:api_key, :text)
    end
  end
end
