defmodule SecondProduct do
  @moduledoc "A product outside the umbrella, on the test kit."

  def greeting, do: LagrangeApp.Config.get_env(:second_product, :greeting, "hello")

  def region, do: LagrangeApp.Env.get("SECOND_PRODUCT_REGION", "us")
end
