defmodule Lagrange.Resource.TestRepo.Migrations.CreateKitCodes do
  use Ecto.Migration

  def change do
    for {table, amount} <- [kit_codes: [], kit_codes_loose: [precision: 20, scale: 2]] do
      create table(table, primary_key: false) do
        add(:id, :uuid, primary_key: true)
        add(:tenant_id, :text, null: false)
        add(:code, :text, null: false)
        add(:amount, :decimal, [null: false] ++ amount)
      end
    end

    create(unique_index(:kit_codes, [:tenant_id, :code], name: :kit_codes_unique_code_index))
  end
end
