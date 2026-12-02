defmodule Mix.Tasks.Lagrange.Services.Down do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Stops the product's development services, keeping their data"

  @moduledoc """
  Stops what `mix lagrange.services.up` started. The named volumes stay, so the next `up`
  finds the same databases and objects (`deployment/FR-282`).

      mix lagrange.services.down
  """
  @moduledoc tier: :public
  use Mix.Task

  @impl Mix.Task
  def run(_argv), do: Mix.Tasks.Lagrange.Services.Up.compose(File.cwd!(), ["down"])
end
