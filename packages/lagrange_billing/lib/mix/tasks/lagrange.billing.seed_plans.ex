defmodule Mix.Tasks.Lagrange.Billing.SeedPlans do
  use Boundary, classify_to: Lagrange.Billing
  @shortdoc "Writes the product's price list into billing_plans"

  @moduledoc """
  Puts the product's price list, from `config :lagrange_billing, :plans_path`
  or the path given, in `billing_plans`.

      mix lagrange.billing.seed_plans
      mix lagrange.billing.seed_plans path/to/plans.yaml

  Idempotent: keyed on `key`, so a second run updates each plan in place and
  adds no row. A plan removed from the file stays, since subscriptions may
  still name it.
  """
  @moduledoc tier: :public
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run(args) do
    result =
      Lagrange.Platform.Release.run_operator(fn ->
        case args do
          [path] -> Lagrange.Billing.seed_plans(path)
          [] -> Lagrange.Billing.seed_plans()
        end
      end)

    case result do
      {:ok, keys} ->
        Mix.shell().info("billing plans -- seeded: #{Enum.join(keys, ", ")}")

      {:error, error} ->
        Mix.shell().error("billing plans -- failed: #{inspect(error)}")
        exit({:shutdown, 1})
    end
  end
end
