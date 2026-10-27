defmodule SecondProduct.Repo.Migrations.CreateSubscribers do
  use Ecto.Migration

  def change do
    create table(:subscribers) do
      add :email, :string, null: false
      add :digest_at, :utc_datetime, null: false
    end
  end
end
