defmodule Lagrange.Resource.TestRepo.Migrations.CreateInvariantGrants do
  use Ecto.Migration

  def change do
    create table(:invariant_grants, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:tenant_id, :text, null: false)
      add(:credits_left, :bigint, null: false)
    end
  end
end
