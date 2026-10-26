defmodule Mix.Tasks.Axonn.Billing.SeedPlans do
  use Boundary, classify_to: Axonn.Billing
  @shortdoc "Writes the plans in priv/billing/plans.yaml into billing_plans"

  @moduledoc """
  Puts the platform's price list in `billing_plans`.

      mix axonn.billing.seed_plans
      mix axonn.billing.seed_plans path/to/plans.yaml

  Idempotent: keyed on `key`, so a second run updates each plan in place and
  adds no row. A plan removed from the file stays, since subscriptions may
  still name it.
  """
  use Mix.Task

  @requirements ["axonn.headless", "app.start"]

  @impl Mix.Task
  def run(args) do
    result =
      Axonn.Platform.Release.run_operator(fn ->
        case args do
          [path] -> Axonn.Billing.seed_plans(path)
          [] -> Axonn.Billing.seed_plans()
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
