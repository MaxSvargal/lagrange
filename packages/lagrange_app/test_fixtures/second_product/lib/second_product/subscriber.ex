defmodule SecondProduct.Subscriber do
  @moduledoc false
  use Ecto.Schema

  schema "subscribers" do
    field :email, :string
    field :digest_at, :utc_datetime
  end
end
