defmodule FixtureProduct.Endpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :fixture_product
end

defmodule FixtureProduct.SignIn do
  @moduledoc false
  def sign_in(conn, member), do: Plug.Conn.assign(conn, :member, member)
end
