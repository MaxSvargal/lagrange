defmodule LagrangeConsole.Product do
  @moduledoc "The monitoring console's product declaration (`monitoring-console/FR-032`)."
  use Lagrange.Product

  identity do
    name("Lagrange Console")
    currency(:usd)
  end
end
