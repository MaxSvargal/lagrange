defmodule Lagrange.Resource.TestRepo.Migrations.CreateSecretTokens do
  use Ecto.Migration

  def change do
    create table(:secret_tokens, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:token, :text)
      add(:settings, :text)
    end
  end
end
