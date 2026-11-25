defmodule Lagrange.Resource.TestRepo.Migrations.CreateKitTickets do
  use Ecto.Migration

  def change do
    create table(:kit_tickets, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:tenant_id, :text)
      add(:status, :text)
    end
  end
end
