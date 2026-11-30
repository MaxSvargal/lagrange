defmodule Lagrange.Resource.TestRepo.Migrations.CreateKitGrants do
  use Ecto.Migration

  def change do
    create table(:kit_grants, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:bought, :bigint, null: false)
      add(:left, :bigint, null: false)
      add(:state, :text, null: false)
    end

    create(
      constraint(:kit_grants, :left_within_bought, check: ~s("left" >= 0 AND "left" <= bought))
    )
  end
end
