defmodule Axonn.Billing.Provider do
  @moduledoc """
  The payment provider boundary.

  Billing resources hold only opaque references (`customer_ref`,
  `subscription_ref`, `event_ref`) and a provider key. A second provider is
  one module implementing these callbacks plus its entries in
  `Axonn.Billing.Plan.provider_refs`.

  A verified webhook yields events in the platform's own shape:

      %{
        ref: "evt_…",
        type: "subscription.updated",
        occurred_at: ~U[…],
        customer_ref: "cus_…",
        subscription: %{
          ref: "sub_…",
          status: "active",
          price: "price_…",
          current_period_start: ~U[…],
          current_period_end: ~U[…]
        } | nil
      }

  `status` is one of `trialing`, `active`, `past_due`, `canceled` and
  `incomplete`; a provider maps its own statuses onto those.

  Every write takes an idempotency key, so a retried call is one call at the
  provider.
  """

  @type event :: %{
          ref: String.t(),
          type: String.t(),
          occurred_at: DateTime.t(),
          customer_ref: String.t() | nil,
          subscription: map() | nil
        }

  @type headers :: [{String.t(), String.t()}]

  @doc "The key resources store as `provider`, and the webhook path's segment."
  @callback key() :: String.t()

  @callback verify_webhook(raw_body :: binary(), headers()) ::
              {:ok, [event()]} | {:error, :unverified}

  @doc "Creates the provider's customer for a tenant. Returns its reference."
  @callback create_customer(tenant :: map()) :: {:ok, String.t()} | {:error, term()}

  @doc "A hosted checkout for `refs` (the plan's `provider_refs` entry)."
  @callback checkout_url(
              customer_ref :: String.t(),
              refs :: map(),
              success_url :: String.t(),
              cancel_url :: String.t()
            ) :: {:ok, String.t()} | {:error, term()}

  @callback portal_url(customer_ref :: String.t(), return_url :: String.t()) ::
              {:ok, String.t()} | {:error, term()}

  @doc """
  Moves the subscription to the plan `refs` names (the plan's `provider_refs`
  entry, as `checkout_url/4` takes), every priced item in one request.
  """
  @callback change_plan(subscription_ref :: String.t(), refs :: map(), key :: String.t()) ::
              :ok | {:error, term()}

  @doc """
  One subscription's current state at the provider, in the map a webhook
  event carries as `subscription`.
  """
  @callback fetch_subscription(subscription_ref :: String.t()) ::
              {:ok, map()} | {:error, term()}

  @callback cancel(subscription_ref :: String.t(), key :: String.t()) :: :ok | {:error, term()}

  @doc "Credits `amount` in the currency's minor unit to the customer's balance."
  @callback credit(customer_ref :: String.t(), amount :: pos_integer(), key :: String.t()) ::
              :ok | {:error, term()}

  @callback report_usage(customer_ref :: String.t(), tokens :: pos_integer(), key :: String.t()) ::
              :ok | {:error, term()}
end
