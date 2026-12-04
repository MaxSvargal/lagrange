defmodule Mix.Tasks.Host.Env.Example do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Writes .env.example from the product's name table"

  @moduledoc """
  Writes `.env.example`: every variable the product and the extensions it registers declare
  for production, one `NAME=` line each, grouped by the extension that declares it, with
  `# required in prod` above the required ones (`deployment/FR-283`). A product keeps it
  current with gatehouse's `registries` `env: [template: ".env.example"]`.

      mix host.env.example
  """
  @moduledoc tier: :public
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Mix.Task.run("app.config")

    product =
      case Lagrange.Config.fetch_env(:lagrange_kernel, :product) do
        {:ok, product} -> product
        :error -> Mix.raise("host.env.example: no product is configured under :lagrange_kernel")
      end

    File.write!(".env.example", Lagrange.Product.Names.env_example(product))
    Mix.shell().info("wrote .env.example")
  end
end
