defmodule MyApp.Billing.Subscriptions do
  @moduledoc """
  Each subscriber's subscription and every change to it. A period is charged
  once: its charge row is unique per period and its provider key per
  attempt (`PaymentProviders.Renewal`). A charge is paid only when its
  provider, asked, says so for its amount. Nothing here removes a
  subscriber's records.
  """

  require Ash.Query
  require Logger

  alias PaymentProviders.{Notification, Period, Proration, Provider, Renewal}
  alias PaymentProviders.Providers.Fake, as: Clock
  alias MyApp.Billing.{Charge, Notice, PaymentMethod, Plans, Subscription}

  @renewable [:trialing, :active, :past_due]
  @day 86_400

  # template: if organizations?
  @doc "The subscriber `who` acts for: their current organization."
  def subscriber(%{user: %{}, organization_id: organization}) when is_binary(organization),
    do: organization

  # template: else
  @doc "The subscriber `who` acts for: their account."
  def subscriber(%{user: %{id: user_id}}) when is_binary(user_id), do: user_id
  # template: end
  def subscriber(_who), do: nil

  # template: if organizations?
  @doc "Whether `who` may change their subscriber's billing (design D9)."
  def manager?(%{user: %{}, role: role}), do: Plans.manager?(role)
  # template: else
  @doc "Whether `who` may change their subscriber's billing."
  def manager?(%{user: %{}}), do: true
  # template: end
  def manager?(_who), do: false

  # template: if organizations?
  @doc "Every subscriber `actor` belongs to."
  def subscribers(%{id: user_id} = user) when is_binary(user_id),
    do: Enum.map(MyApp.Accounts.Teams.memberships(user), & &1.organization_id)

  # template: else
  @doc "Every subscriber `actor` is."
  def subscribers(%{id: user_id}) when is_binary(user_id), do: [user_id]
  # template: end
  def subscribers(_actor), do: []

  # template: if organizations?
  defp seats(subscriber), do: max(length(MyApp.Accounts.Teams.members(subscriber)), 1)
  # template: else
  defp seats(_subscriber), do: 1
  # template: end

  # template: if organizations?
  defp email(subscriber) do
    case Enum.find(MyApp.Accounts.Teams.members(subscriber), &(&1.role == "owner")) do
      %{user: %{email: email}} -> to_string(email)
      _none -> nil
    end
  end

  # template: else
  defp email(subscriber) do
    case Ash.get(MyApp.Accounts.User, subscriber, authorize?: false) do
      {:ok, %{email: email}} -> to_string(email)
      _none -> nil
    end
  end

  # template: end

  def current(subscriber) when is_binary(subscriber) do
    Subscription
    |> Ash.Query.filter(subscriber_id == ^subscriber)
    |> Ash.read_one!(authorize?: false)
  end

  def current(_subscriber), do: nil

  @doc "The plan `subscriber` has now: its subscription's while it runs, else the free plan."
  def plan(subscriber) do
    case current(subscriber) do
      %{state: state, plan: name} when state in @renewable -> Plans.get(name) || Plans.free()
      _ended -> Plans.free()
    end
  end

  def running?(%{state: state}), do: state in @renewable
  def running?(_subscription), do: false

  @doc "Whether `subscription`'s subscriber may still start a trial: once per subscriber."
  def trial?(nil), do: true
  def trial?(%{state: :incomplete, trial_ends_at: nil}), do: true
  def trial?(_subscription), do: false

  def notices(subscriber) when is_binary(subscriber) do
    Notice
    |> Ash.Query.filter(subscriber_id == ^subscriber)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  def notices(_subscriber), do: []

  def receipts(subscriber) when is_binary(subscriber) do
    Charge
    |> Ash.Query.filter(subscriber_id == ^subscriber and status == :paid)
    |> Ash.Query.sort(paid_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  def receipts(_subscriber), do: []

  @doc "Every subscription, for the owner."
  def all do
    Subscription
    |> Ash.Query.sort(updated_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  @doc "The plans on sale: the free ones, and the paid ones a configured provider renews in their currency."
  def pricing, do: Enum.filter(Plans.all(), &(not Plans.paid?(&1) or offered(&1) != []))

  defp offered(plan), do: Provider.recurring(Plans.currency(plan))

  @doc """
  Subscribes `subscriber` to plan `name`: a new subscription pays at
  checkout, and a running one changes plan.
  """
  def subscribe(subscriber, name, origin) do
    case current(subscriber) do
      %{state: state} when state in [:active, :past_due] -> change(subscriber, name)
      _none -> checkout(subscriber, name, origin)
    end
  end

  defp checkout(subscriber, name, origin) do
    with {:ok, plan} <- paid_plan(name),
         [provider | _others] <- offered(plan),
         {:ok, subscription} <- open(subscriber),
         {:ok, charge} <- first_charge(subscription, plan, provider),
         {:ok, %{ref: ref, redirect: url}} <-
           provider.start(
             order(charge, plan),
             origin <> "/billing/return?charge=" <> charge.id,
             "sub-first-" <> charge.id,
             save_method: true
           ),
         {:ok, _charge} <- record(charge, %{ref: ref}) do
      {:redirect, url}
    else
      [] -> {:error, "Payments for this plan are not set up yet."}
      {:error, message} when is_binary(message) -> {:error, message}
      other -> failed("checkout", other)
    end
  end

  defp paid_plan(name) do
    case Plans.get(name) do
      nil -> {:error, "There is no such plan."}
      plan -> if Plans.paid?(plan), do: {:ok, plan}, else: {:error, "That plan is free."}
    end
  end

  @doc "`subscriber`'s subscription, opened when it has none."
  def open(subscriber) when is_binary(subscriber) do
    case current(subscriber) do
      nil ->
        case Subscription
             |> Ash.Changeset.for_create(:open, %{subscriber_id: subscriber})
             |> Ash.create(authorize?: false) do
          {:ok, subscription} -> {:ok, subscription}
          {:error, _taken} -> {:ok, current(subscriber)}
        end

      subscription ->
        {:ok, subscription}
    end
  end

  defp first_charge(subscription, plan, provider) do
    waiting =
      Charge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :first and status == :pending and
          plan == ^plan["name"] and provider == ^provider.id()
      )
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.limit(1)
      |> Ash.read_one!(authorize?: false)

    waiting || open_charge(subscription, :first, plan, provider.id(), Clock.now())
  end

  defp open_charge(subscription, kind, plan, provider, period_start, amount \\ nil) do
    seats = seats(subscription.subscriber_id)

    Charge
    |> Ash.Changeset.for_create(:open, %{
      subscription_id: subscription.id,
      subscriber_id: subscription.subscriber_id,
      kind: kind,
      plan: plan["name"],
      period_start: period_start,
      provider: provider,
      amount: amount || Plans.price(plan, seats),
      currency: Plans.currency(plan),
      seats: seats
    })
    |> Ash.create(authorize?: false)
  end

  defp order(charge, plan) do
    %{
      id: charge.id,
      attempt: charge.attempt,
      currency: charge.currency,
      total_cents: charge.amount,
      lines: [%{name: Plans.title(plan) <> " plan", unit_cents: charge.amount, quantity: 1}]
    }
  end

  defp record(charge, changes) do
    charge
    |> Ash.Changeset.for_update(:record, changes)
    |> Ash.update(authorize?: false)
  end

  @doc "Confirms charge `id` of `subscriber` with its provider, after the customer paid it."
  def confirm_charge(subscriber, id) do
    with %Charge{ref: ref} = charge when is_binary(ref) <- charge(subscriber, id),
         {:ok, provider} <- Provider.fetch(charge.provider) do
      case provider.payment(ref) do
        {:ok, %{status: :succeeded} = payment} ->
          if Renewal.paid_in_full?(payment, charge),
            do: settle(charge.id, payment),
            else: {:error, "The payment was for a different amount, so it was not counted."}

        {:ok, %{status: :canceled}} ->
          record(charge, %{status: :declined})
          {:error, "The payment was not completed."}

        {:ok, _waiting} ->
          {:ok, :pending}

        {:error, reason} ->
          failed("confirm", reason)
      end
    else
      _unknown -> {:error, "There is no such payment."}
    end
  end

  defp charge(subscriber, id) when is_binary(subscriber) and is_binary(id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Charge
        |> Ash.Query.filter(id == ^id and subscriber_id == ^subscriber)
        |> Ash.read_one!(authorize?: false)

      :error ->
        nil
    end
  end

  defp charge(_subscriber, _id), do: nil

  @doc """
  Where the customer confirms charge `id`, when its provider asks them
  to: its page, `:no_page` when the provider gave none, or `nil`.
  """
  def pay_url(subscriber, id) do
    case charge(subscriber, id) do
      %Charge{status: :requires_action, action_url: url} when is_binary(url) -> url
      %Charge{status: :requires_action} -> :no_page
      _nothing -> nil
    end
  end

  @doc """
  Marks charge `id` paid and applies it, in one transaction: a first
  charge starts the subscription, a renewal advances its period and an
  upgrade switches its plan. A charge already paid changes nothing.
  """
  def settle(id, payment) do
    MyApp.Repo.transaction(fn ->
      charge =
        Charge
        |> Ash.Query.filter(id == ^id)
        |> Ash.Query.lock(:for_update)
        |> Ash.read_one!(authorize?: false)

      case charge do
        %Charge{status: :paid} -> charge
        %Charge{} -> apply_paid(charge, payment)
      end
    end)
  end

  defp apply_paid(charge, payment) do
    now = Clock.now()
    {:ok, paid} = record(charge, %{status: :paid, paid_at: now})
    subscription = Ash.get!(Subscription, charge.subscription_id, authorize?: false)
    plan = Plans.get(charge.plan) || Plans.free()

    case charge.kind do
      :first ->
        ends = Period.shift(now, 1, Plans.interval(plan))

        advance!(subscription, :active, %{
          plan: charge.plan,
          provider: charge.provider,
          payment_method_id: method_id(charge, payment) || subscription.payment_method_id,
          anchor_at: now,
          current_period_start: now,
          current_period_end: ends,
          due_at: ends,
          failures: 0,
          cancel_at_period_end: false,
          next_plan: nil,
          seats: charge.seats
        })

      :renewal ->
        anchor = subscription.anchor_at || charge.period_start

        later =
          if DateTime.compare(now, charge.period_start) == :gt, do: now, else: charge.period_start

        ends = Period.following(anchor, later, Plans.interval(plan))

        advance!(subscription, :active, %{
          anchor_at: anchor,
          current_period_start: charge.period_start,
          current_period_end: ends,
          due_at: ends,
          failures: 0,
          seats: charge.seats
        })

      :upgrade ->
        advance!(subscription, nil, %{plan: charge.plan, next_plan: nil})
    end

    notice!(
      charge.subscriber_id,
      :receipt,
      "Paid #{MyAppWeb.Checkout.price(charge.amount, charge.currency)} for the #{Plans.title(plan)} plan.",
      "/billing"
    )

    paid
  end

  defp method_id(charge, %{method: ref}) when is_binary(ref) do
    existing =
      PaymentMethod
      |> Ash.Query.filter(
        subscriber_id == ^charge.subscriber_id and provider == ^charge.provider and ref == ^ref
      )
      |> Ash.read_one!(authorize?: false)

    method =
      existing ||
        PaymentMethod
        |> Ash.Changeset.for_create(:save, %{
          subscriber_id: charge.subscriber_id,
          provider: charge.provider,
          ref: ref
        })
        |> Ash.create!(authorize?: false)

    method.id
  end

  defp method_id(_charge, _payment), do: nil

  @doc "Starts plan `name`'s trial for `subscriber`, without a payment method; once per subscriber."
  def trial(subscriber, name) do
    with {:ok, plan} <- paid_plan(name),
         days when days > 0 <- Plans.trial_days(plan),
         {:ok, subscription} <- open(subscriber),
         true <- trial?(subscription) do
      now = Clock.now()
      ends = DateTime.add(now, days * @day, :second)

      advance(subscription, :trialing, %{
        plan: name,
        trial_ends_at: ends,
        current_period_start: now,
        current_period_end: ends,
        due_at: ends
      })
    else
      false -> {:error, "This subscription has already had its trial."}
      0 -> {:error, "This plan has no trial."}
      {:error, message} when is_binary(message) -> {:error, message}
      other -> failed("trial", other)
    end
  end

  @doc "Cancels `subscriber`'s subscription at the end of its paid period."
  def cancel(subscriber) do
    case current(subscriber) do
      %{state: state} = subscription when state in @renewable ->
        advance(subscription, nil, %{cancel_at_period_end: true, next_plan: nil})

      _none ->
        {:error, "There is no subscription to cancel."}
    end
  end

  @doc """
  Moves `subscriber` to plan `name`: an upgrade at once, charging the
  prorated difference for the rest of the period (design D6); a
  downgrade or the free plan at the end of the period.
  """
  def change(subscriber, name) do
    subscription = current(subscriber)
    target = Plans.get(name)

    cond do
      is_nil(target) ->
        {:error, "There is no such plan."}

      not running?(subscription) ->
        {:error, "Subscribe to a plan first."}

      name == subscription.plan ->
        advance(subscription, nil, %{cancel_at_period_end: false, next_plan: nil})

      not Plans.paid?(target) ->
        cancel(subscriber)

      subscription.state == :trialing ->
        advance(subscription, nil, %{plan: name, next_plan: nil})

      Plans.price(target, subscription.seats) > Plans.price(plan(subscriber), subscription.seats) ->
        upgrade(subscription, target)

      true ->
        advance(subscription, nil, %{next_plan: name, cancel_at_period_end: false})
    end
  end

  defp upgrade(subscription, target) do
    now = Clock.now()
    period = DateTime.diff(subscription.current_period_end, subscription.current_period_start)
    remaining = DateTime.diff(subscription.current_period_end, now)
    current = Plans.get(subscription.plan) || Plans.free()

    amount =
      Proration.upgrade(
        Plans.price(current, subscription.seats),
        Plans.price(target, subscription.seats),
        remaining,
        max(period, 1)
      )

    with {:ok, provider} <- Provider.fetch(subscription.provider),
         false <- amount == 0,
         method when is_binary(method) <- method_ref(subscription),
         {:ok, charge} <- upgrade_charge(subscription, target, provider, now, amount) do
      upgrade_step(provider, charge, method, target)
    else
      true -> advance(subscription, nil, %{plan: target["name"], next_plan: nil})
      nil -> {:error, "Add a payment method first: subscribe again from the pricing page."}
      other -> failed("upgrade", other)
    end
  end

  defp upgrade_charge(subscription, target, provider, now, amount) do
    open =
      Charge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :upgrade and plan == ^target["name"] and
          provider == ^provider.id() and status in [:pending, :requires_action] and
          period_start >= ^subscription.current_period_start
      )
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.limit(1)
      |> Ash.read_one!(authorize?: false)

    if open,
      do: {:ok, open},
      else: open_charge(subscription, :upgrade, target, provider.id(), now, amount)
  end

  defp upgrade_step(_provider, %Charge{status: :requires_action} = charge, _method, _target),
    do: {:redirect, "/billing/pay/" <> charge.id}

  defp upgrade_step(provider, charge, method, target) do
    case Renewal.step(provider, step(charge, method, target), &record_step/2) do
      {:paid, _charge} ->
        settle(charge.id, nil)

      {:requires_action, _charge, url} ->
        record_by_id(charge.id, %{action_url: url})
        {:redirect, "/billing/pay/" <> charge.id}

      {:declined, _charge, _reason} ->
        record_by_id(charge.id, %{status: :declined})
        {:error, "Your card was declined, so the plan did not change."}

      {:mismatch, _charge, _payment} ->
        {:error, "The payment was for a different amount, so it was not counted."}

      {:pending, _charge} ->
        {:ok, :pending}

      {:error, reason} ->
        failed("upgrade", reason)
    end
  end

  @doc """
  Renews `subscription` when it is due on the renewals clock: ends a
  trial without a payment method, ends a cancelled subscription, charges
  the period once, retries a failed charge and lapses one unpaid seven
  days after its period ended.
  """
  def renew(%Subscription{id: id}) do
    subscription = Ash.get!(Subscription, id, authorize?: false)
    now = Clock.now()

    cond do
      not due?(subscription, now) ->
        {:ok, subscription}

      subscription.cancel_at_period_end ->
        advance(subscription, :canceled, %{due_at: nil})

      subscription.state == :trialing and is_nil(subscription.payment_method_id) ->
        end_trial(subscription)

      true ->
        subscription |> next_plan() |> charge_period(now)
    end
  end

  defp due?(%{state: state, due_at: %DateTime{} = due}, now) when state in @renewable,
    do: DateTime.compare(due, now) != :gt

  defp due?(_subscription, _now), do: false

  defp next_plan(%{next_plan: name} = subscription) when is_binary(name) do
    {:ok, subscription} = advance(subscription, nil, %{plan: name, next_plan: nil})
    subscription
  end

  defp next_plan(subscription), do: subscription

  defp charge_period(subscription, now) do
    plan = Plans.get(subscription.plan) || Plans.free()

    lapsing? =
      subscription.state == :past_due and
        DateTime.compare(now, Renewal.lapses_at(subscription.current_period_end)) != :lt

    with {:ok, provider} <- Provider.fetch(subscription.provider),
         {:ok, charge} <- renewal_charge(subscription, plan, provider) do
      charge = if charge.status == :declined and not lapsing?, do: retry(charge), else: charge

      cond do
        charge.status == :paid ->
          {:ok, subscription}

        lapsing? and is_nil(charge.ref) ->
          lapse(subscription)

        true ->
          subscription
          |> outcome(
            Renewal.step(provider, step(charge, method_ref(subscription), plan), &record_step/2),
            plan,
            now
          )
          |> then(fn
            {:paid, _charge} -> {:ok, subscription}
            {:held, held} -> {:ok, held}
            _unpaid when lapsing? -> lapse(subscription)
            result -> result
          end)
      end
    else
      other ->
        Logger.warning("renewal of subscription #{subscription.id} waits: #{inspect(other)}")
        {:ok, subscription}
    end
  end

  defp outcome(_subscription, {:paid, charge}, _plan, _now) do
    settle(charge.id, nil)
    {:paid, charge}
  end

  defp outcome(subscription, {:declined, charge, reason}, plan, now) do
    record_by_id(charge.id, %{status: :declined})

    failed!(
      subscription,
      now,
      :failed,
      "Your payment for the #{Plans.title(plan)} plan did not go through (#{reason}).",
      "/billing"
    )
  end

  defp outcome(subscription, {:requires_action, charge, url}, plan, now) do
    record_by_id(charge.id, %{action_url: url})

    failed!(
      subscription,
      now,
      :action,
      "Confirm the payment for the #{Plans.title(plan)} plan on your bank's page. You can use another card there.",
      "/billing/pay/" <> charge.id
    )
  end

  defp outcome(subscription, {:pending, _charge}, _plan, _now), do: {:ok, subscription}

  defp outcome(subscription, {:mismatch, _charge, _payment}, _plan, now) do
    {:ok, held} = advance(subscription, nil, %{due_at: DateTime.add(now, @day, :second)})
    {:held, held}
  end

  defp outcome(subscription, {:error, reason}, _plan, _now) do
    Logger.warning("renewal of subscription #{subscription.id} waits: #{inspect(reason)}")
    {:ok, subscription}
  end

  defp failed!(subscription, now, kind, text, link) do
    failures = subscription.failures + 1
    notice!(subscription.subscriber_id, kind, text, link)

    advance(subscription, :past_due, %{
      failures: failures,
      due_at: Renewal.retry_at(failures, now, subscription.current_period_end)
    })
  end

  defp renewal_charge(subscription, plan, provider) do
    period_start = subscription.current_period_end

    find = fn ->
      Charge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :renewal and period_start == ^period_start
      )
      |> Ash.read_one!(authorize?: false)
    end

    case find.() do
      nil ->
        case open_charge(subscription, :renewal, plan, provider.id(), period_start) do
          {:ok, charge} -> {:ok, charge}
          {:error, _taken} -> {:ok, find.()}
        end

      charge ->
        {:ok, charge}
    end
  end

  defp retry(charge) do
    {:ok, charge} =
      record(charge, %{status: :pending, attempt: charge.attempt + 1, ref: nil, action_url: nil})

    charge
  end

  defp step(charge, method, plan) do
    %{
      id: charge.id,
      subscription_id: charge.subscription_id,
      period_start: charge.period_start,
      attempt: charge.attempt,
      method: method,
      amount: charge.amount,
      currency: charge.currency,
      ref: charge.ref,
      description: Plans.title(plan) <> " plan",
      email: email(charge.subscriber_id),
      return_url: MyAppWeb.Endpoint.url() <> "/billing"
    }
  end

  defp record_step(step, changes) do
    with {:ok, _charge} <- record_by_id(step.id, changes), do: {:ok, Map.merge(step, changes)}
  end

  defp record_by_id(id, changes), do: Charge |> Ash.get!(id, authorize?: false) |> record(changes)

  defp method_ref(%{payment_method_id: id}) when is_binary(id) do
    case Ash.get(PaymentMethod, id, authorize?: false) do
      {:ok, method} -> method.ref
      _missing -> nil
    end
  end

  defp method_ref(_subscription), do: nil

  defp lapse(subscription) do
    plan = Plans.get(subscription.plan) || Plans.free()

    notice!(
      subscription.subscriber_id,
      :lapsed,
      "Your #{Plans.title(plan)} subscription lapsed. Your records are kept.",
      "/billing"
    )

    advance(subscription, :lapsed, %{due_at: nil})
  end

  defp end_trial(subscription) do
    plan = Plans.get(subscription.plan) || Plans.free()

    notice!(
      subscription.subscriber_id,
      :trial_ended,
      "Your #{Plans.title(plan)} trial has ended. Your records are kept.",
      "/pricing"
    )

    advance(subscription, :canceled, %{due_at: nil})
  end

  defp advance(subscription, to, changes) do
    subscription
    |> Ash.Changeset.for_update(:advance, Map.put(changes, :to, to))
    |> Ash.update(authorize?: false)
  end

  defp advance!(subscription, to, changes) do
    {:ok, subscription} = advance(subscription, to, changes)
    subscription
  end

  defp notice!(subscriber, kind, text, link) do
    Notice
    |> Ash.Changeset.for_create(:post, %{
      subscriber_id: subscriber,
      kind: kind,
      text: text,
      link: link
    })
    |> Ash.create!(authorize?: false)
  end

  defp failed(step, reason) do
    Logger.warning("billing #{step} failed: #{inspect(reason)}")
    {:error, "This could not be done just now. Please try again."}
  end

  @doc "A provider's notification about a subscription charge."
  def notify(id, conn) do
    case Provider.fetch(id) do
      {:ok, provider} -> Notification.handle(provider, conn, orders())
      :error -> {404, :unknown_provider}
    end
  end

  @doc "Subscription charges, as `PaymentProviders.Notification` reads and pays them."
  def orders do
    %{
      find: fn provider, ref ->
        Charge
        |> Ash.Query.filter(provider == ^provider and ref == ^ref)
        |> Ash.read_one(authorize?: false)
        |> as_order()
      end,
      get: fn id ->
        case Ecto.UUID.cast(id) do
          {:ok, id} -> Charge |> Ash.get(id, authorize?: false) |> as_order()
          :error -> :error
        end
      end,
      mark_paid: fn order, payment -> settle(order.id, payment) end
    }
  end

  defp as_order({:ok, %Charge{} = charge}) do
    {:ok,
     %{
       id: charge.id,
       total_cents: charge.amount,
       currency: charge.currency,
       state: charge.status,
       provider: charge.provider,
       provider_ref: charge.ref
     }}
  end

  defp as_order(_none), do: :error
end
