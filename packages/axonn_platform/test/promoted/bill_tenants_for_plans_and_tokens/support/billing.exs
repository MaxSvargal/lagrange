defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support do
  @moduledoc """
  What every billing grader shares: the fake provider switched on, a plan,
  a subscribed tenant, and consumption.

  Every provider exchange goes through `Axonn.Billing.Providers.Fake`, the
  provider the graders script. A subscription is made the way a
  deployment makes one: a billing account at the provider, then the
  provider's signed webhook, received, stored and processed. There is no
  hand-inserted subscription row; a fixture that wrote one would keep
  passing after the mirror broke.

  The provider setting is global, so every module that uses this is
  `async: false`.
  """

  import ExUnit.Assertions

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators

  @included 1_000

  def included_tokens, do: @included

  @doc "Configures `provider` (a module or nil) for the rest of the test."
  def use_provider(provider) do
    previous = Application.get_env(:axonn, Axonn.Billing)

    config =
      case provider do
        nil -> []
        module -> [provider: module, webhook_secret: Axonn.Billing.Secret.new("whsec_contract")]
      end

    Application.put_env(:axonn, Axonn.Billing, config)
    if provider == Fake, do: Fake.reset()

    ExUnit.Callbacks.on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Billing, previous),
        else: Application.delete_env(:axonn, Axonn.Billing)
    end)

    :ok
  end

  @doc "The paid plan every grader subscribes to, with a small allowance."
  def plan!(key \\ "team", included \\ @included) do
    Axonn.Billing.seed_plan!(
      %{
        key: key,
        tier: :pro,
        prices: %{"USD" => 2500},
        included_tokens: included,
        provider_refs: %{"fake" => %{"price" => "price_#{key}", "meter_price" => "meter_#{key}"}}
      },
      authorize?: false
    )
  end

  def account!(tenant) do
    {:ok, account} = Axonn.Billing.ensure_account(tenant, authorize?: false)
    account
  end

  @doc """
  A signed webhook carrying one subscription event, received and processed.
  Returns what `Axonn.Billing.Webhook.deliver/3` returned.
  """
  def deliver!(tenant, plan, status, opts \\ []) do
    event = subscription_event(tenant, plan, status, opts)
    {body, headers} = Fake.webhook([event])
    result = Axonn.Billing.Webhook.deliver("fake", body, headers)
    drain()
    result
  end

  def subscription_event(tenant, plan, status, opts \\ []) do
    account = account!(tenant)
    now = DateTime.utc_now()
    period_start = Keyword.get(opts, :period_start, DateTime.add(now, -1, :day))

    Fake.subscription_event(
      ref: Keyword.get(opts, :ref, "evt_#{System.unique_integer([:positive])}"),
      occurred_at: Keyword.get(opts, :occurred_at, now),
      customer_ref: account.customer_ref,
      subscription: %{
        ref: Keyword.get(opts, :subscription_ref, "sub_#{tenant.id}"),
        status: to_string(status),
        price: plan.provider_refs["fake"]["price"],
        current_period_start: period_start,
        current_period_end: Keyword.get(opts, :period_end, DateTime.add(period_start, 30, :day))
      }
    )
  end

  def subscribe!(tenant, plan, opts \\ []) do
    assert {:ok, _events} = deliver!(tenant, plan, :active, opts)
    subscription!(tenant)
  end

  def drain do
    Oban.drain_queue(queue: :billing_events, with_recursion: true)
  end

  def subscription!(tenant) do
    Axonn.Billing.Subscription
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  def tenant!(tenant), do: Ash.get!(Axonn.Tenancy.Tenant, tenant.id, authorize?: false)

  def provider_events do
    Ash.read!(Axonn.Billing.ProviderEvent, authorize?: false)
  end

  @doc "Records `tokens` input tokens for `tenant` at `at`, funded by `funding`."
  def consume!(tenant, tokens, funding \\ :platform_supplied, at \\ DateTime.utc_now()) do
    Axonn.Metering.ConsumptionRecord
    |> Ash.Changeset.for_create(
      :record,
      %{
        source: "contract",
        source_event_id: "contract:#{System.unique_integer([:positive])}",
        key_origin: :platform_synthesized,
        tenant_ref: tenant.id,
        quantity: Decimal.new(tokens),
        unit: :input_tokens,
        backend_kind: :delegated_cli,
        funding_source: funding,
        measurement: :self_reported,
        occurred_at: at
      },
      actor: Generators.Accounts.platform_admin()
    )
    |> Ash.create!()
  end
end
