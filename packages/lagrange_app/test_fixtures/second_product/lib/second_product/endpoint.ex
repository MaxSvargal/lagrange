defmodule SecondProduct.HelloController do
  use Phoenix.Controller, formats: [:json]

  def show(conn, _params) do
    json(conn, %{greeting: SecondProduct.greeting(), region: SecondProduct.region()})
  end
end

defmodule SecondProduct.Router do
  use Phoenix.Router

  get "/hello", SecondProduct.HelloController, :show
end

defmodule SecondProduct.Endpoint do
  use Phoenix.Endpoint, otp_app: :second_product

  plug SecondProduct.Router
end
