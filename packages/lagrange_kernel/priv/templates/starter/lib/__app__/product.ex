defmodule MyApp.Product do
  @moduledoc "MyApp's product declaration."
  use Lagrange.Product

  identity do
    name("MyApp")
    currency(:usd)
  end

  engine do
    pipelines(MyApp.Pipelines)
  end
end
