defmodule Lagrange.TestKitWeb.Fixture.Product do
  @moduledoc "The product the kit's web fixtures serve: its router mounts no platform routes."
  use Lagrange.Product

  identity do
    name("Fixture")
    theme(:fixture)
    currency(:usd)
  end
end
