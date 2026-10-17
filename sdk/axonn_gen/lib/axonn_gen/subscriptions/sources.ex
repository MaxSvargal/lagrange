defmodule AxonnGen.Subscriptions.Sources do
  @moduledoc """
  The billing domain the `subscriptions` item adds (`design/FR-339`,
  `design/FR-340`, `design/FR-341`), written for `my_app`.
  """

  def domain do
    ~S'''
    defmodule MyApp.Billing do
      @moduledoc "Subscriptions to the application's plans (`design/FR-339`)."

      use Ash.Domain, otp_app: :my_app

      resources do
        resource MyApp.Billing.Subscription
        resource MyApp.Billing.Charge
        resource MyApp.Billing.PaymentMethod
        resource MyApp.Billing.Notice
      end
    end
    '''
  end

  def plans do
    ~S'''
    defmodule MyApp.Billing.Plans do
      @moduledoc """
      The plans this application sells, from its plan file (`design/FR-339`).
      A plan without a price is free and applies to every subscriber without
      a paid one. With no plans at all, everything is allowed.
      """

      @path Path.expand("../../../.axonn/plan.json", __DIR__)
      @external_resource @path

      @plan (case File.read(@path) do
               {:ok, json} -> Jason.decode!(json)
               {:error, _missing} -> %{}
             end)

      @plans Map.get(@plan, "plans") || []
      @managers for {role, grants} <- Map.get(@plan, "roles") || %{},
                    grants == "*" or "manage_billing" in List.wrap(grants),
                    do: role
      @free (cond do
               @plans == [] ->
                 %{"name" => "free", "title" => "Free", "grants" => "*", "limits" => %{}}

               plan = Enum.find(@plans, &(not (is_integer(&1["price"]) and &1["price"] > 0))) ->
                 plan

               true ->
                 %{"name" => "none", "title" => "No plan", "grants" => [], "limits" => %{}}
             end)

      def all, do: @plans

      def get(name), do: Enum.find(@plans, &(&1["name"] == name))

      def free, do: @free

      def paid?(%{"price" => price}) when is_integer(price), do: price > 0
      def paid?(_plan), do: false

      def title(plan), do: plan["title"] || String.capitalize(to_string(plan["name"]))
      def currency(plan), do: plan["currency"] || "USD"
      def interval(plan), do: plan["interval"] || "month"
      def per_member?(plan), do: plan["per"] == "member"

      def trial_days(%{"trial_days" => days}) when is_integer(days) and days > 0, do: days
      def trial_days(_plan), do: 0

      @doc "What `plan` costs a period for `seats` members."
      def price(plan, seats), do: AxonnPayments.Proration.amount(plan["price"] || 0, seats, per_member?(plan))

      def grants?(plan, operation) do
        case plan["grants"] do
          "*" -> true
          grants -> to_string(operation) in List.wrap(grants)
        end
      end

      @doc "The most rows of `key` (an entity, or `members`) `plan` allows, or nil."
      def limit(plan, key) do
        case get_in(plan, ["limits", key]) do
          limit when is_integer(limit) -> limit
          _unlimited -> nil
        end
      end

      @doc "The cheapest paid plan that grants `operation`."
      def granting(operation), do: cheapest(&grants?(&1, operation))

      @doc "The cheapest paid plan that allows more than `count` of `key`."
      def roomier(key, count), do: cheapest(&(limit(&1, key) == nil or limit(&1, key) > count))

      defp cheapest(fit) do
        @plans
        |> Enum.filter(&(paid?(&1) and fit.(&1)))
        |> Enum.min_by(& &1["price"], fn -> nil end)
      end

      @doc "Whether `role` may subscribe, change plan or cancel (design D9)."
      def manager?(role), do: role == "owner" or role in @managers
    end
    '''
  end

  def entitlements do
    ~S'''
    defmodule MyApp.Billing.Entitlements do
      @moduledoc """
      What the subscriber's plan allows (`design/FR-339`, design D5), asked by
      `MyApp.Accounts.Checks.Entitled` and `MyApp.Accounts.Changes.Within`. A
      refusal names the plan that allows it and where to get it.
      """

      alias MyApp.Accounts.Refusal
      alias MyApp.Billing.{Plans, Subscriptions}

      def check(subscriber, operation) do
        if Plans.grants?(Subscriptions.plan(subscriber), operation),
          do: :ok,
          else: {:refused, outside(subscriber, operation)}
      end

      def limit(subscriber, key) do
        plan = Subscriptions.plan(subscriber)
        {Plans.limit(plan, key), plan}
      end

      @doc "`:ok` when the plan has room for one more `key` beside `count`, else `{:refused, refusal}`."
      def room(subscriber, key, count) do
        case limit(subscriber, key) do
          {limit, plan} when is_integer(limit) and count >= limit -> {:refused, over_limit(subscriber, key, limit, plan)}
          _room -> :ok
        end
      end

      def over_limit(subscriber, key, limit, plan) do
        said = "The #{Plans.title(plan)} plan allows #{limit} #{noun(key)}."
        former = lapsed(subscriber)

        cond do
          former && (Plans.limit(former, key) || limit + 1) > limit ->
            refusal(said <> " Renew your #{Plans.title(former)} subscription at /billing to add more.", "/billing")

          roomier = Plans.roomier(key, limit) ->
            refusal(
              said <> " The #{Plans.title(roomier)} plan allows #{allows(roomier, key)}: upgrade at /pricing.",
              "/pricing"
            )

          true ->
            refusal(said, nil)
        end
      end

      defp outside(subscriber, operation) do
        action = operation |> to_string() |> String.replace("_", " ") |> String.capitalize()
        former = lapsed(subscriber)

        cond do
          former && Plans.grants?(former, operation) ->
            refusal("#{action} needs your #{Plans.title(former)} subscription. Renew it at /billing.", "/billing")

          plan = Plans.granting(operation) ->
            refusal("#{action} is part of the #{Plans.title(plan)} plan. Subscribe at /pricing.", "/pricing")

          true ->
            refusal("#{action} is not part of your plan.", nil)
        end
      end

      defp lapsed(subscriber) do
        case Subscriptions.current(subscriber) do
          %{state: :lapsed, plan: name} -> Plans.get(name)
          _not_lapsed -> nil
        end
      end

      defp allows(plan, key) do
        case Plans.limit(plan, key) do
          nil -> "any number of #{noun(key)}"
          limit -> "#{limit} #{noun(key)}"
        end
      end

      defp noun("members"), do: "members"

      defp noun(entity) do
        word = entity |> Macro.underscore() |> String.replace("_", " ")
        if String.ends_with?(word, "s"), do: word, else: word <> "s"
      end

      defp refusal(explain, link), do: Refusal.exception(explain: explain, link: link)
    end
    '''
  end

  @doc "`MyApp.Billing.Subscriptions`, for an application with or without organizations."
  def subscriptions(organizations?) do
    who =
      if organizations? do
        ~S'''
          @doc "The subscriber `who` acts for: their current organization."
          def subscriber(%{user: %{}, organization_id: organization}) when is_binary(organization),
            do: organization

          def subscriber(_who), do: nil

          @doc "Whether `who` may change their subscriber's billing (design D9)."
          def manager?(%{user: %{}, role: role}), do: Plans.manager?(role)
          def manager?(_who), do: false

          @doc "Every subscriber `actor` belongs to."
          def subscribers(%{id: user_id} = user) when is_binary(user_id),
            do: Enum.map(MyApp.Accounts.Teams.memberships(user), & &1.organization_id)

          def subscribers(_actor), do: []

          defp seats(subscriber), do: max(length(MyApp.Accounts.Teams.members(subscriber)), 1)

          defp email(subscriber) do
            case Enum.find(MyApp.Accounts.Teams.members(subscriber), &(&1.role == "owner")) do
              %{user: %{email: email}} -> to_string(email)
              _none -> nil
            end
          end
        '''
      else
        ~S'''
          @doc "The subscriber `who` acts for: their account."
          def subscriber(%{user: %{id: user_id}}) when is_binary(user_id), do: user_id
          def subscriber(_who), do: nil

          @doc "Whether `who` may change their subscriber's billing."
          def manager?(%{user: %{}}), do: true
          def manager?(_who), do: false

          @doc "Every subscriber `actor` is."
          def subscribers(%{id: user_id}) when is_binary(user_id), do: [user_id]
          def subscribers(_actor), do: []

          defp seats(_subscriber), do: 1

          defp email(subscriber) do
            case Ash.get(MyApp.Accounts.User, subscriber, authorize?: false) do
              {:ok, %{email: email}} -> to_string(email)
              _none -> nil
            end
          end
        '''
      end

    String.replace(subscriptions_body(), "  __WHO__\n", who)
  end

  defp subscriptions_body do
    ~S'''
    defmodule MyApp.Billing.Subscriptions do
      @moduledoc """
      Each subscriber's subscription and every change to it
      (`design/FR-339`, `design/FR-340`, `design/FR-341`). A period is charged
      once: its charge row is unique per period and its provider key per
      attempt (`AxonnPayments.Renewal`). A charge is paid only when its
      provider, asked, says so for its amount. Nothing here removes a
      subscriber's records.
      """

      require Ash.Query
      require Logger

      alias AxonnPayments.{Clock, Notification, Period, Proration, Provider, Renewal}
      alias MyApp.Billing.{Charge, Notice, PaymentMethod, Plans, Subscription}

      @renewable [:trialing, :active, :past_due]
      @day 86_400

      __WHO__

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
            later = if DateTime.compare(now, charge.period_start) == :gt, do: now, else: charge.period_start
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
          |> Ash.Query.filter(subscriber_id == ^charge.subscriber_id and provider == ^charge.provider and ref == ^ref)
          |> Ash.read_one!(authorize?: false)

        method =
          existing ||
            PaymentMethod
            |> Ash.Changeset.for_create(:save, %{subscriber_id: charge.subscriber_id, provider: charge.provider, ref: ref})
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

      @doc "Cancels `subscriber`'s subscription at the end of its paid period (`design/FR-341`)."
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

        if open, do: {:ok, open}, else: open_charge(subscription, :upgrade, target, provider.id(), now, amount)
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
      days after its period ended (`design/FR-340`, design D3, D4).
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
        lapsing? = subscription.state == :past_due and DateTime.compare(now, Renewal.lapses_at(subscription.current_period_end)) != :lt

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
              |> outcome(Renewal.step(provider, step(charge, method_ref(subscription), plan), &record_step/2), plan, now)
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

        failed!(subscription, now, :failed,
          "Your payment for the #{Plans.title(plan)} plan did not go through (#{reason}).",
          "/billing"
        )
      end

      defp outcome(subscription, {:requires_action, charge, url}, plan, now) do
        record_by_id(charge.id, %{action_url: url})

        failed!(subscription, now, :action,
          "Your bank asks you to confirm the payment for the #{Plans.title(plan)} plan.",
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
          |> Ash.Query.filter(subscription_id == ^subscription.id and kind == :renewal and period_start == ^period_start)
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
        {:ok, charge} = record(charge, %{status: :pending, attempt: charge.attempt + 1, ref: nil, action_url: nil})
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
          email: email(charge.subscriber_id)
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
        |> Ash.Changeset.for_create(:post, %{subscriber_id: subscriber, kind: kind, text: text, link: link})
        |> Ash.create!(authorize?: false)
      end

      defp failed(step, reason) do
        Logger.warning("billing #{step} failed: #{inspect(reason)}")
        {:error, "This could not be done just now. Please try again."}
      end

      @doc "A provider's notification about a subscription charge (`design/FR-334`)."
      def notify(id, conn) do
        case Provider.fetch(id) do
          {:ok, provider} -> Notification.handle(provider, conn, orders())
          :error -> {404, :unknown_provider}
        end
      end

      @doc "Subscription charges, as `AxonnPayments.Notification` reads and pays them."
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
    '''
  end

  def subscription do
    ~S'''
    defmodule MyApp.Billing.Subscription do
      @moduledoc """
      A subscriber's subscription (`design/FR-340`, design D4): its plan,
      period and state. `:renew` runs when `due_at` passes on the renewals
      clock, through `MyApp.Billing.Subscriptions.renew/1`.
      """

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Billing,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshOban, AshStateMachine]

      require Ash.Query

      postgres do
        table "billing_subscriptions"
        repo MyApp.Repo
      end

      state_machine do
        initial_states [:incomplete]
        default_initial_state :incomplete

        transitions do
          transition :advance, from: [:incomplete, :lapsed, :canceled], to: [:incomplete, :active]
          transition :advance, from: :incomplete, to: :trialing
          transition :advance, from: :trialing, to: [:trialing, :active, :past_due, :canceled]
          transition :advance, from: :active, to: [:active, :past_due, :canceled]
          transition :advance, from: :past_due, to: [:active, :past_due, :lapsed, :canceled]
        end
      end

      oban do
        triggers do
          trigger :renew do
            action :renew
            read_action :due
            worker_read_action :read
            stream_with :full_read
            lock_for_update? false
            queue :billing
            max_attempts 3
            worker_module_name MyApp.Billing.Subscription.Workers.Renew
            scheduler_module_name MyApp.Billing.Subscription.Schedulers.Renew
          end
        end
      end

      actions do
        defaults [:read]

        read :due do
          description "Subscriptions whose renewal, retry or end is due on the renewals clock."
          pagination keyset?: true, required?: false

          prepare fn query, _context ->
            now = AxonnPayments.Clock.now()

            Ash.Query.filter(
              query,
              not is_nil(due_at) and due_at <= ^now and state in [:trialing, :active, :past_due]
            )
          end
        end

        create :open do
          description "Opens a subscriber's subscription, before its first payment or trial."
          accept [:subscriber_id]
        end

        update :advance do
          description "Moves the subscription to state `to`, with its plan, period and schedule."
          require_atomic? false

          accept [
            :plan,
            :provider,
            :payment_method_id,
            :anchor_at,
            :current_period_start,
            :current_period_end,
            :trial_ends_at,
            :cancel_at_period_end,
            :next_plan,
            :seats,
            :due_at,
            :failures
          ]

          argument :to, :atom

          change fn changeset, _context ->
            case Ash.Changeset.get_argument(changeset, :to) do
              nil -> changeset
              state -> AshStateMachine.transition_state(changeset, state)
            end
          end
        end

        update :renew do
          description "Renews, retries, ends or lapses the subscription when it is due."
          require_atomic? false
          transaction? false
          manual MyApp.Billing.Renew
        end
      end

      policies do
        bypass AshOban.Checks.AshObanInteraction do
          authorize_if always()
        end

        policy action_type(:read) do
          authorize_if MyApp.Billing.Checks.Subscriber
        end
      end

      attributes do
        uuid_primary_key :id
        attribute :subscriber_id, :uuid, allow_nil?: false, public?: true
        attribute :plan, :string, public?: true
        attribute :provider, :string, public?: true
        attribute :payment_method_id, :uuid, public?: true
        attribute :anchor_at, :utc_datetime_usec, public?: true
        attribute :current_period_start, :utc_datetime_usec, public?: true
        attribute :current_period_end, :utc_datetime_usec, public?: true
        attribute :trial_ends_at, :utc_datetime_usec, public?: true
        attribute :cancel_at_period_end, :boolean, allow_nil?: false, default: false, public?: true
        attribute :next_plan, :string, public?: true
        attribute :seats, :integer, allow_nil?: false, default: 1, public?: true
        attribute :due_at, :utc_datetime_usec, public?: true
        attribute :failures, :integer, allow_nil?: false, default: 0, public?: true
        timestamps()
      end

      identities do
        identity :one_per_subscriber, [:subscriber_id]
      end
    end
    '''
  end

  def renew do
    ~S'''
    defmodule MyApp.Billing.Renew do
      @moduledoc "The subscription's `:renew` action (`design/FR-340`)."

      use Ash.Resource.ManualUpdate

      @impl true
      def update(changeset, _opts, _context), do: MyApp.Billing.Subscriptions.renew(changeset.data)
    end
    '''
  end

  def charge do
    ~S'''
    defmodule MyApp.Billing.Charge do
      @moduledoc """
      One charge of a subscription (`design/FR-340`, design D3): unique per
      period and kind, so a period is charged once whatever runs twice.
      `ref` is the provider's payment, recorded before it is confirmed.
      """

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Billing,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "billing_charges"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        create :open do
          description "Opens a charge for a period, with the amount its plan costs then."

          accept [
            :subscription_id,
            :subscriber_id,
            :kind,
            :plan,
            :period_start,
            :provider,
            :amount,
            :currency,
            :seats
          ]
        end

        update :record do
          description "Records what the provider answered about the charge."
          accept [:status, :attempt, :ref, :action_url, :paid_at]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if MyApp.Billing.Checks.Subscriber
        end
      end

      attributes do
        uuid_primary_key :id
        attribute :subscription_id, :uuid, allow_nil?: false, public?: true
        attribute :subscriber_id, :uuid, allow_nil?: false, public?: true

        attribute :kind, :atom,
          allow_nil?: false,
          public?: true,
          constraints: [one_of: [:first, :renewal, :upgrade]]

        attribute :plan, :string, allow_nil?: false, public?: true
        attribute :period_start, :utc_datetime_usec, allow_nil?: false, public?: true

        attribute :status, :atom,
          allow_nil?: false,
          default: :pending,
          public?: true,
          constraints: [one_of: [:pending, :requires_action, :paid, :declined]]

        attribute :attempt, :integer, allow_nil?: false, default: 1, public?: true
        attribute :ref, :string, public?: true
        attribute :provider, :string, allow_nil?: false, public?: true
        attribute :amount, :integer, allow_nil?: false, public?: true, constraints: [min: 0]
        attribute :currency, :string, allow_nil?: false, public?: true
        attribute :seats, :integer, allow_nil?: false, default: 1, public?: true
        attribute :action_url, :string, public?: true
        attribute :paid_at, :utc_datetime_usec, public?: true
        timestamps()
      end

      identities do
        identity :one_per_period, [:subscription_id, :kind, :period_start]
      end
    end
    '''
  end

  def payment_method do
    ~S'''
    defmodule MyApp.Billing.PaymentMethod do
      @moduledoc "A subscriber's saved payment method: the provider's reference to it, never card data."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Billing,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "billing_payment_methods"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        create :save do
          description "Saves the method a provider returned with a paid checkout."
          accept [:subscriber_id, :provider, :ref]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if MyApp.Billing.Checks.Subscriber
        end
      end

      attributes do
        uuid_primary_key :id
        attribute :subscriber_id, :uuid, allow_nil?: false, public?: true
        attribute :provider, :string, allow_nil?: false, public?: true
        attribute :ref, :string, allow_nil?: false, public?: true, sensitive?: true
        timestamps()
      end
    end
    '''
  end

  def notice do
    ~S'''
    defmodule MyApp.Billing.Notice do
      @moduledoc "What a subscriber is told about their billing (design D7), shown whether or not mail is set up."

      use Ash.Resource,
        otp_app: :my_app,
        domain: MyApp.Billing,
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]

      postgres do
        table "billing_notices"
        repo MyApp.Repo
      end

      actions do
        defaults [:read]

        create :post do
          description "Tells the subscriber about a failure, a lapse, a receipt or a trial's end."
          accept [:subscriber_id, :kind, :text, :link]
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if MyApp.Billing.Checks.Subscriber
        end
      end

      attributes do
        uuid_primary_key :id
        attribute :subscriber_id, :uuid, allow_nil?: false, public?: true

        attribute :kind, :atom,
          allow_nil?: false,
          public?: true,
          constraints: [one_of: [:failed, :action, :lapsed, :receipt, :trial_ended]]

        attribute :text, :string, allow_nil?: false, public?: true
        attribute :link, :string, public?: true
        timestamps()
      end
    end
    '''
  end

  def subscriber_check do
    ~S'''
    defmodule MyApp.Billing.Checks.Subscriber do
      @moduledoc "The actor belongs to the row's subscriber, so one subscriber never reads another's billing."

      use Ash.Policy.FilterCheck

      import Ash.Expr

      @impl true
      def describe(_opts), do: "the actor belongs to the subscriber"

      @impl true
      def filter(actor, _authorizer, _opts),
        do: expr(subscriber_id in ^MyApp.Billing.Subscriptions.subscribers(actor))
    end
    '''
  end

  def jobs do
    ~S'''
    defmodule MyApp.Billing.Jobs do
      @moduledoc """
      The job runner renewals run on: Oban, with the AshOban triggers. Where
      the migrations run after the application starts, as in its tests, it
      starts from `start/0` once they ran.
      """

      def child_spec(_opts) do
        if Application.get_env(:my_app, __MODULE__)[:after_migrations],
          do: Supervisor.child_spec(Task.child_spec(fn -> :ok end), id: __MODULE__),
          else: oban()
      end

      def start, do: Supervisor.start_child(MyApp.Supervisor, oban())

      defp oban do
        config = AshOban.config(Application.fetch_env!(:my_app, :ash_domains), Application.fetch_env!(:my_app, Oban))
        Supervisor.child_spec({Oban, config}, id: Oban)
      end
    end
    '''
  end

  @doc "The test support that puts a person's subscriber on a plan granting an operation."
  def entitled do
    ~S'''
    defmodule MyApp.Billing.Entitled do
      @moduledoc "For tests: puts a person's subscriber on the cheapest plan that grants an operation, without a payment."

      alias MyApp.Billing.{Plans, Subscriptions}

      def entitled(who, operation) do
        subscriber = Subscriptions.subscriber(who)

        with true <- is_binary(subscriber),
             false <- Plans.grants?(Subscriptions.plan(subscriber), operation),
             %{} = plan <- Plans.granting(operation) do
          subscribe!(subscriber, plan)
        end

        who
      end

      defp subscribe!(subscriber, plan) do
        {:ok, subscription} = Subscriptions.open(subscriber)
        now = AxonnPayments.Clock.now()
        ends = AxonnPayments.Period.shift(now, 1, Plans.interval(plan))

        subscription
        |> Ash.Changeset.for_update(:advance, %{
          to: :active,
          plan: plan["name"],
          anchor_at: now,
          current_period_start: now,
          current_period_end: ends,
          due_at: ends
        })
        |> Ash.update!(authorize?: false)
      end
    end
    '''
  end

  def oban_migration do
    ~S'''
    defmodule MyApp.Repo.Migrations.AddObanJobs do
      use Ecto.Migration

      def up, do: Oban.Migration.up()
      def down, do: Oban.Migration.down(version: 1)
    end
    '''
  end

  @doc "The test that one subscriber cannot read or change another's billing."
  def isolation_test(organizations?) do
    member =
      if organizations? do
        ~S'''
          defp member(name) do
            user = user(name)
            organization = Ash.Seed.seed!(MyApp.Accounts.Organization, %{name: name})
            Ash.Seed.seed!(MyApp.Accounts.Membership, %{user_id: user.id, organization_id: organization.id, role: "owner"})
            {user, organization.id}
          end
        '''
      else
        ~S'''
          defp member(name) do
            user = user(name)
            {user, user.id}
          end
        '''
      end

    String.replace(
      ~S'''
      defmodule MyApp.Billing.SubscriberIsolationTest do
        use ExUnit.Case, async: false

        alias MyApp.Billing.{Charge, Notice, Subscription, Subscriptions}

        setup do
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(MyApp.Repo)
        end

        test "one subscriber cannot read or change another's billing" do
          {ours, our_subscriber} = member("ours")
          {_theirs, their_subscriber} = member("theirs")
          {:ok, _ours} = Subscriptions.open(our_subscriber)
          {:ok, theirs} = Subscriptions.open(their_subscriber)

          Ash.Seed.seed!(Notice, %{subscriber_id: their_subscriber, kind: :failed, text: "Theirs", link: "/billing"})

          Ash.Seed.seed!(Charge, %{
            subscription_id: theirs.id,
            subscriber_id: their_subscriber,
            kind: :first,
            plan: "pro",
            period_start: DateTime.utc_now(),
            provider: "fake",
            amount: 100,
            currency: "USD"
          })

          assert [%{subscriber_id: ^our_subscriber}] = Ash.read!(Subscription, actor: ours)
          assert {:error, _not_found} = Ash.get(Subscription, theirs.id, actor: ours)
          assert [] = Ash.read!(Charge, actor: ours)
          assert [] = Ash.read!(Notice, actor: ours)

          assert {:error, %Ash.Error.Forbidden{}} =
                   theirs
                   |> Ash.Changeset.for_update(:advance, %{plan: "free"}, actor: ours)
                   |> Ash.update()

          assert Ash.get!(Subscription, theirs.id, authorize?: false).plan == nil
        end

        defp user(name) do
          Ash.Seed.seed!(MyApp.Accounts.User, %{
            email: "#{name}-#{System.unique_integer([:positive])}@example.com",
            hashed_password: Bcrypt.hash_pwd_salt("a password of theirs")
          })
        end

      __MEMBER__end
      ''',
      "__MEMBER__",
      member
    )
  end
end
