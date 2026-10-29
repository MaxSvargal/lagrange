defmodule LagrangePayments do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  The names an installed application and the platform share
  (`sandbox/FR-245`): the environment variables holding the Stripe secret key
  and the webhook signing secret, and the webhook's path. The events the
  webhook takes are `LagrangePayments.Providers.Stripe.events/0`.
  """

  @doc "The environment variable holding the Stripe secret key."
  @spec secret_key_name() :: String.t()
  def secret_key_name, do: "STRIPE_SECRET_KEY"

  @doc "The environment variable holding the webhook's signing secret."
  @spec webhook_secret_name() :: String.t()
  def webhook_secret_name, do: "STRIPE_WEBHOOK_SECRET"

  @doc "Where the application receives Stripe's webhook."
  @spec webhook_path() :: String.t()
  def webhook_path, do: "/webhooks/stripe"
end
