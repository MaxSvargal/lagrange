defmodule Axonn.Billing.Providers.StripeLiveTest do
  @moduledoc """
  Stripe test mode, end to end. Excluded
  unless `AXONN_INTEGRATION_STRIPE=1`; the only other input is
  `STRIPE_SECRET_KEY` in the repo-root `.env`, a test-mode key (`sk_test_` or
  a restricted `rk_test_`). A live-mode key is refused before any call.

  The suite provisions what it needs in the test account, found again by
  lookup key on the next run: a product, two licensed prices, the
  `axonn_tokens` meter and a metered overage price.

  It creates a customer, opens a checkout, subscribes the customer with
  Stripe's test card, changes the plan, reports usage and cancels. After
  each step it reads the account's own events from `GET /v1/events` and
  delivers them through `Axonn.Billing.Webhook.deliver/3`, signed with a
  local webhook secret, so the mirror and the tenant's plan are graded
  against the payloads Stripe really sends. That stands in for
  `stripe listen`, which needs the Stripe CLI and a signing secret per
  session; the signature scheme itself is graded by
  `Axonn.Billing.Providers.StripeTest`.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  # guards: billing/FR-001 billing/FR-003

  @moduletag :stripe_live
  @moduletag :network
  @moduletag timeout: 180_000

  require Ash.Query

  alias Axonn.Billing.Providers.Stripe
  alias Axonn.Platform.TestSupport.Generators

  @webhook_secret "whsec_axonn_live_local"
  @subscription_events ~w(customer.subscription.created customer.subscription.updated
                          customer.subscription.deleted)

  setup do
    key = System.get_env("STRIPE_SECRET_KEY")
    assert key, "STRIPE_SECRET_KEY is not set"

    assert String.starts_with?(key, ["sk_test_", "rk_test_"]),
           "refusing to run against a live-mode key"

    previous = Application.get_env(:axonn, Axonn.Billing)

    Application.put_env(:axonn, Axonn.Billing,
      provider: Stripe,
      secret_key: Axonn.Billing.Secret.new(key),
      webhook_secret: Axonn.Billing.Secret.new(@webhook_secret),
      meter_event_name: "axonn_tokens"
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Billing, previous),
        else: Application.delete_env(:axonn, Axonn.Billing)
    end)

    %{prices: provision!()}
  end

  @tag subject: "Axonn.Billing/customer-subscribes-changes-plan-reports"
  test "a customer subscribes, changes plan, reports usage and cancels; the mirror follows",
       %{prices: prices} do
    since = System.os_time(:second) - 5
    tenant = Generators.Tenancy.active_tenant()

    team = plan!("live-team", prices.team, prices.overage)
    scale = plan!("live-scale", prices.scale, prices.overage)

    {:ok, account} = Axonn.Billing.ensure_account(tenant, authorize?: false)
    assert String.starts_with?(account.customer_ref, "cus_")

    assert {:ok, "https://checkout.stripe.com" <> _} =
             Axonn.Billing.checkout_url(
               tenant,
               team,
               "https://axonn.test/settings",
               "https://axonn.test/settings",
               authorize?: false
             )

    # Checkout needs a browser; the test card is attached directly instead.
    pm = stripe!(:post, "/v1/payment_methods/pm_card_visa/attach", customer: account.customer_ref)

    sub =
      stripe!(:post, "/v1/subscriptions", [
        {"customer", account.customer_ref},
        {"items[0][price]", prices.overage},
        {"items[1][price]", prices.team},
        {"default_payment_method", pm["id"]}
      ])

    assert sub["status"] == "active"

    mirror = follow!(account.customer_ref, since, &(&1 && &1.status == :active))
    assert mirror.subscription_ref == sub["id"]
    assert mirror.plan_id == team.id
    assert tenant!(tenant).plan == :pro

    # The metered item was listed first: the plan change must swap the other.
    assert :ok =
             Stripe.change_plan(
               sub["id"],
               %{"price" => prices.scale, "meter_price" => prices.overage},
               Ash.UUID.generate()
             )

    mirror = follow!(account.customer_ref, since, &(&1 && &1.plan_id == scale.id))
    assert mirror.status == :active

    # The overage item is still there, and the first plan's price is absent.
    items = stripe!(:get, "/v1/subscriptions/#{sub["id"]}")["items"]["data"]

    assert items |> Enum.map(& &1["price"]["id"]) |> Enum.sort() ==
             Enum.sort([prices.scale, prices.overage])

    assert :ok = Stripe.report_usage(account.customer_ref, 1, Ash.UUID.generate())

    assert :ok = Stripe.cancel(sub["id"], Ash.UUID.generate())
    follow!(account.customer_ref, since, &(&1 && &1.status == :canceled))
    assert tenant!(tenant).plan == :free
  end

  # -- The account's fixtures -------------------------------------------------

  defp provision! do
    product =
      case stripe!(:get, "/v1/products/axonn_live_test") do
        %{"id" => id} ->
          id

        _missing ->
          stripe!(:post, "/v1/products", id: "axonn_live_test", name: "Axonn live test")["id"]
      end

    meter = meter!()

    %{
      team: price!(product, "axonn_live_team", unit_amount: 1_000),
      scale: price!(product, "axonn_live_scale", unit_amount: 5_000),
      overage:
        price!(product, "axonn_live_overage",
          unit_amount: 1,
          "recurring[usage_type]": "metered",
          "recurring[meter]": meter
        )
    }
  end

  defp meter! do
    %{"data" => meters} = stripe!(:get, "/v1/billing/meters?status=active&limit=100")

    case Enum.find(meters, &(&1["event_name"] == "axonn_tokens")) do
      %{"id" => id} ->
        id

      nil ->
        stripe!(:post, "/v1/billing/meters",
          display_name: "Axonn tokens",
          event_name: "axonn_tokens",
          "default_aggregation[formula]": "sum",
          "customer_mapping[type]": "by_id",
          "customer_mapping[event_payload_key]": "stripe_customer_id",
          "value_settings[event_payload_key]": "value"
        )["id"]
    end
  end

  defp price!(product, lookup_key, form) do
    case stripe!(:get, "/v1/prices?lookup_keys[]=#{lookup_key}") do
      %{"data" => [%{"id" => id} | _]} ->
        id

      _none ->
        stripe!(
          :post,
          "/v1/prices",
          [
            product: product,
            lookup_key: lookup_key,
            currency: "usd",
            "recurring[interval]": "month"
          ] ++ form
        )["id"]
    end
  end

  defp plan!(key, price, meter_price) do
    Axonn.Billing.seed_plan!(
      %{
        key: key,
        tier: :pro,
        included_tokens: 0,
        provider_refs: %{"stripe" => %{"price" => price, "meter_price" => meter_price}}
      },
      authorize?: false
    )
  end

  # -- Events -----------------------------------------------------------------

  # Delivers the customer's subscription events since `since`, oldest first,
  # until the mirror satisfies `done?`. Stripe lists an event a moment after
  # the call that caused it, so this polls for up to a minute.
  defp follow!(customer_ref, since, done?, attempts \\ 30) do
    for event <- events(customer_ref, since), do: deliver!(event)
    Oban.drain_queue(queue: :billing_events, with_recursion: true)

    mirror =
      Axonn.Billing.Subscription
      |> Ash.Query.filter(provider == "stripe")
      |> Ash.read!(authorize?: false)
      |> Enum.find(&(&1.subscription_ref in subscription_refs(customer_ref, since)))

    cond do
      done?.(mirror) ->
        mirror

      attempts > 0 ->
        Process.sleep(2_000)
        follow!(customer_ref, since, done?, attempts - 1)

      true ->
        flunk("the mirror never reached the expected state: #{inspect(mirror)}")
    end
  end

  defp events(customer_ref, since) do
    types = Enum.map_join(@subscription_events, "&", &"types[]=#{&1}")

    stripe!(:get, "/v1/events?limit=100&created[gte]=#{since}&#{types}")["data"]
    |> Enum.filter(&(get_in(&1, ["data", "object", "customer"]) == customer_ref))
    |> Enum.reverse()
  end

  defp subscription_refs(customer_ref, since) do
    for event <- events(customer_ref, since), do: get_in(event, ["data", "object", "id"])
  end

  defp deliver!(event) do
    body = Jason.encode!(event)
    now = System.os_time(:second)
    signature = AxonnPayments.Webhook.sign(body, @webhook_secret, now)

    assert {:ok, _stored} =
             Axonn.Billing.Webhook.deliver("stripe", body, [{"stripe-signature", signature}])
  end

  defp tenant!(tenant), do: Ash.get!(Axonn.Tenancy.Tenant, tenant.id, authorize?: false)

  defp stripe!(method, path, form \\ []) do
    options = [
      method: method,
      url: "https://api.stripe.com" <> path,
      auth: {:bearer, System.fetch_env!("STRIPE_SECRET_KEY")},
      headers: [{"stripe-version", Stripe.Request.version()}],
      retry: false
    ]

    options = if method == :get, do: options, else: Keyword.put(options, :form, form)
    %Req.Response{status: status, body: body} = Req.request!(options)

    cond do
      status in 200..299 -> body
      method == :get and status == 404 -> nil
      true -> flunk("Stripe #{method} #{path} answered #{status}: #{inspect(body["error"])}")
    end
  end
end
