defmodule Lagrange.Billing.CreditPacks do
  @moduledoc """
  Prepaid credits (`billing/FR-022`, `FR-023`, `FR-025`): the packs a
  product seeds, a purchase on the provider's hosted page that becomes a
  grant once the payment is confirmed, and the draw that settles a period's
  consumption past the allowance against grants, soonest-expiring first.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Billing
  alias Lagrange.Billing.{CreditDraw, CreditGrant, CreditPack, CreditPurchase, Payments}

  @draw_lock_namespace 0x4158_4E33

  @doc """
  Writes every pack in `path` (default `priv/billing/credit_packs.yaml`,
  `packs:` a list of `key`, `credits`, `prices` and `validity_months`). A
  pack already stored keeps the operator's values; no file seeds nothing.
  Returns the keys in file order.
  """
  @spec seed(Path.t()) :: {:ok, [String.t()]} | {:error, term()}
  def seed(path \\ Application.app_dir(:lagrange_billing, "priv/billing/credit_packs.yaml")) do
    if File.regular?(path) do
      with {:ok, %{"packs" => packs}} when is_list(packs) <- YamlElixir.read_from_file(path) do
        Ash.transact(CreditPack, fn ->
          Enum.reduce_while(packs, [], fn pack, keys ->
            case Billing.seed_credit_pack(pack, authorize?: false) do
              {:ok, seeded} -> {:cont, [seeded.key | keys]}
              {:error, error} -> {:halt, {:error, error}}
            end
          end)
        end)
        |> case do
          {:ok, keys} when is_list(keys) -> {:ok, Enum.reverse(keys)}
          {:error, error} -> {:error, error}
        end
      end
    else
      {:ok, []}
    end
  end

  @doc "The packs priced in `currency` (default the release's), fewest credits first."
  @spec offered(String.t()) :: [CreditPack.t()]
  def offered(currency \\ Billing.currency()) do
    code = LagrangePayments.Money.normalize(currency)

    CreditPack
    |> Ash.Query.filter(not is_nil(prices[^code]))
    |> Ash.Query.sort(credits: :asc, key: :asc)
    |> Ash.read!(system())
  end

  @doc """
  Opens an order for pack `pack_key` and starts its one-off payment on the
  provider's hosted page, returning to `return_url`: `{:ok, %{purchase,
  redirect}}`. A pack with no price in the release's currency is refused
  with `:unpriced`. `opts`: `email` for the provider's receipt, `provider`
  the id of an offered provider to pay through (`billing/FR-030`).
  """
  @spec buy(Ash.UUID.t(), String.t(), String.t(), keyword()) ::
          {:ok, %{purchase: CreditPurchase.t(), redirect: String.t()}} | {:error, term()}
  def buy(tenant_id, pack_key, return_url, opts \\ []) do
    currency = Billing.currency()

    with {:ok, pack} <- pack(pack_key),
         amount when is_integer(amount) <- CreditPack.price(pack, currency) || {:error, :unpriced},
         {:ok, provider} <- paying_provider(opts),
         {:ok, price} <- Payments.price(provider, amount, currency),
         {:ok, purchase} <-
           Billing.open_credit_purchase(
             %{
               tenant_id: tenant_id,
               pack_key: pack.key,
               credits: pack.credits,
               validity_months: pack.validity_months,
               total_cents: price.amount,
               currency: price.currency,
               list_amount: price.list_amount,
               list_currency: price.list_currency,
               rate: price.rate
             },
             tenant: tenant_id,
             authorize?: false
           ),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(order(purchase, opts), return_url,
             save_method: false,
             provider: provider
           ),
         {:ok, purchase} <-
           Billing.start_credit_purchase(purchase, %{provider: provider.id(), provider_ref: ref},
             authorize?: false
           ) do
      {:ok, %{purchase: purchase, redirect: redirect}}
    end
  end

  defp pack(key) do
    case CreditPack |> Ash.Query.filter(key == ^key) |> Ash.read_one(authorize?: false) do
      {:ok, nil} -> {:error, :unknown_pack}
      other -> other
    end
  end

  defp paying_provider(opts) do
    with :none <- Payments.resolve(to_string(opts[:provider]), [:default]),
         do: {:error, :payments_disabled}
  end

  defp order(purchase, opts) do
    %{
      id: purchase.id,
      currency: purchase.currency,
      total_cents: purchase.total_cents,
      lines: [
        %{name: "#{purchase.credits} credits", unit_cents: purchase.total_cents, quantity: 1}
      ],
      email: Keyword.get(opts, :email)
    }
  end

  @doc "`tenant_id`'s purchases started at the provider and not yet paid, newest first."
  @spec open_purchases(Ash.UUID.t()) :: [CreditPurchase.t()]
  def open_purchases(tenant_id) do
    CreditPurchase
    |> Ash.Query.filter(state == :open and not is_nil(provider_ref))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(10)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(system())
  end

  @doc """
  Confirms the payment of `purchase` with the provider, for the return page,
  so a lost notification leaves no paid pack ungranted.
  """
  @spec confirm(CreditPurchase.t()) ::
          {:ok, LagrangePayments.Notification.outcome()} | {:error, term()}
  def confirm(%CreditPurchase{provider_ref: ref, provider: id}) when is_binary(ref),
    do: Payments.confirm(ref, orders(), provider: Payments.offered_provider(id))

  def confirm(%CreditPurchase{}), do: {:ok, :unpaid}

  @doc "The order store `LagrangePayments.Notification` marks pack orders paid through."
  @spec orders() :: LagrangePayments.Notification.orders()
  def orders do
    %{
      find: fn provider, ref ->
        case Billing.credit_purchase_by_payment(provider, ref, authorize?: false) do
          {:ok, purchase} -> {:ok, purchase}
          _missing -> :error
        end
      end,
      get: fn id ->
        case Ash.get(CreditPurchase, id, authorize?: false) do
          {:ok, purchase} -> {:ok, purchase}
          _missing -> :error
        end
      end,
      mark_paid: &mark_paid/2
    }
  end

  @doc """
  Marks `purchase` paid by `payment` and makes its one grant, in one
  transaction; a purchase already paid returns its grant. The period's
  draw is settled first, so the grant covers consumption from now on. Parked runs are lifted by the engine's sweep,
  enqueued at once.
  """
  @spec mark_paid(CreditPurchase.t(), map()) :: {:ok, CreditGrant.t()} | {:error, term()}
  def mark_paid(%CreditPurchase{state: :paid} = purchase, payment), do: grant(purchase, payment)

  def mark_paid(%CreditPurchase{} = purchase, payment) do
    _ = Lagrange.Billing.PeriodStanding.of(purchase.tenant_id, force: true)

    Ash.transact([CreditPurchase, CreditGrant], fn ->
      with {:ok, _paid} <-
             Billing.mark_credit_purchase_paid(
               purchase,
               %{provider: payment.provider, provider_ref: payment.ref},
               authorize?: false
             ) do
        grant(purchase, payment)
      end
    end)
    |> case do
      {:ok, grant} ->
        lifted(purchase.tenant_id)
        {:ok, grant}

      {:error, error} ->
        {:error, error}
    end
  end

  defp grant(purchase, payment) do
    Billing.grant_credits(
      %{
        tenant_id: purchase.tenant_id,
        pack_key: purchase.pack_key,
        credits: purchase.credits,
        expires_at: DateTime.shift(DateTime.utc_now(), month: purchase.validity_months),
        provider: payment.provider,
        payment_ref: payment.ref,
        amount: purchase.total_cents,
        currency: purchase.currency
      },
      tenant: purchase.tenant_id,
      authorize?: false
    )
  end

  defp lifted(tenant_id) do
    Billing.broadcast(tenant_id)

    %{}
    |> Oban.Job.new(worker: "Lagrange.Engine.Workers.BudgetLiftWorker", queue: :run_reconcile)
    |> Oban.insert()
    |> case do
      {:ok, _job} -> :ok
      {:error, reason} -> Logger.warning("billing: lift sweep not enqueued: #{inspect(reason)}")
    end
  end

  @doc "The credits left in `tenant_id`'s unexpired, unrefunded grants."
  @spec balance(Ash.UUID.t(), DateTime.t()) :: non_neg_integer()
  def balance(tenant_id, now \\ DateTime.utc_now()),
    do: tenant_id |> spendable(now) |> Enum.sum_by(& &1.credits_left)

  @doc "`tenant_id`'s grants, newest first."
  @spec grants(Ash.UUID.t()) :: [CreditGrant.t()]
  def grants(tenant_id) do
    CreditGrant
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(system())
  end

  @doc "`tenant_id`'s unexpired, unrefunded grants, soonest-expiring first."
  @spec spendable(Ash.UUID.t(), DateTime.t()) :: [CreditGrant.t()]
  def spendable(tenant_id, now \\ DateTime.utc_now()) do
    CreditGrant
    |> Ash.Query.for_read(:spendable, %{now: now})
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(system())
  end

  @doc """
  Settles `tenant_id`'s consumption past its allowance in the period from
  `period_start`, `past_credits` in all, against its grants: what grew since
  the last settlement is drawn from the soonest-expiring grant first,
  spilling to the next; what no grant covers is left to overage or the hard
  limit. Answers the credits left in the grants after it. Nothing grown, or
  no spendable grant without `force: true`, takes no lock and writes
  nothing; `force` is what a new grant's purchase passes, so the grant
  covers only consumption after it. `opts`: `now`, `force`, `grants` (the
  spendable grants, when the caller already read them).
  """
  @spec draw(Ash.UUID.t(), DateTime.t(), non_neg_integer(), keyword()) ::
          {:ok, non_neg_integer()} | {:error, term()}
  def draw(tenant_id, period_start, past_credits, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    grants = Keyword.get_lazy(opts, :grants, fn -> spendable(tenant_id, now) end)
    force? = Keyword.get(opts, :force, false)

    if (force? or grants != []) and owed?(tenant_id, period_start, past_credits, force?) do
      with_tenant_lock(tenant_id, fn -> settle(tenant_id, period_start, past_credits, now) end)
    else
      {:ok, Enum.sum_by(grants, & &1.credits_left)}
    end
  end

  @doc false
  @spec system(keyword()) :: keyword()
  def system(opts \\ []), do: Keyword.put(opts, :authorize?, false)

  @doc """
  Runs `fun` holding `tenant_id`'s credit lock, in one transaction: draws and
  reservations (`billing/FR-032`) of one tenant never overlap.
  """
  @spec with_tenant_lock(Ash.UUID.t(), (-> result)) :: result | {:error, term()}
        when result: term()
  def with_tenant_lock(tenant_id, fun) do
    Lagrange.AdvisoryLock.with_lock(CreditDraw, {@draw_lock_namespace, to_string(tenant_id)}, fun)
  end

  # ⚠️ Read without the lock: a stale draw can only make it lock, never skip.
  defp owed?(tenant_id, period_start, past_credits, force?) do
    case settled(tenant_id, period_start) do
      %CreditDraw{accounted_credits: accounted} -> past_credits > accounted
      _none -> force? or past_credits > 0
    end
  end

  defp settle(tenant_id, period_start, past_credits, now) do
    settled = settled(tenant_id, period_start)
    due = past_credits - settled.accounted_credits
    grants = spendable(tenant_id, now)
    left = Enum.sum_by(grants, & &1.credits_left)

    with true <- due > 0 || {:ok, left},
         {:ok, drawn} <- draw_from(grants, due, 0),
         {:ok, _draw} <-
           Billing.settle_credit_draw(
             %{
               tenant_id: tenant_id,
               period_start: period_start,
               accounted_credits: past_credits,
               drawn_credits: settled.drawn_credits + drawn
             },
             tenant: tenant_id,
             authorize?: false
           ) do
      {:ok, left - drawn}
    end
  end

  defp draw_from(_grants, 0, drawn), do: {:ok, drawn}
  defp draw_from([], _due, drawn), do: {:ok, drawn}

  defp draw_from([grant | rest], due, drawn) do
    take = min(due, grant.credits_left)

    with {:ok, _grant} <- Billing.draw_credits(grant, take, authorize?: false),
         do: draw_from(rest, due - take, drawn + take)
  end

  @doc "The credits `tenant_id`'s grants paid in the period from `period_start`."
  @spec drawn(Ash.UUID.t(), DateTime.t()) :: non_neg_integer()
  def drawn(tenant_id, period_start), do: settled(tenant_id, period_start).drawn_credits

  defp settled(tenant_id, period_start) do
    CreditDraw
    |> Ash.Query.filter(period_start == ^period_start)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %CreditDraw{} = draw} -> draw
      _none -> %{accounted_credits: 0, drawn_credits: 0}
    end
  end
end
