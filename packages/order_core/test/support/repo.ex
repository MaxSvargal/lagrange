defmodule OrderCore.TestRepo do
  use Ecto.Repo, otp_app: :order_core, adapter: Ecto.Adapters.Postgres
end

defmodule OrderCore.TestRepo.Migration do
  use Ecto.Migration

  def up, do: OrderCore.Migration.up()
  def down, do: OrderCore.Migration.down()
end
