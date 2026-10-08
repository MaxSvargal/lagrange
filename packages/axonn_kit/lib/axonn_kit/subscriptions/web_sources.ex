defmodule AxonnKit.Subscriptions.WebSources do
  @moduledoc """
  The pages the `subscriptions` item adds (`design/FR-339`, `design/FR-340`,
  `design/FR-341`), written for `my_app`.
  """

  def pricing_controller do
    ~S'''
    defmodule MyAppWeb.PricingController do
      use MyAppWeb, :controller

      alias MyApp.Billing.Subscriptions

      def index(conn, _params) do
        who = conn.assigns[:who]
        subscriber = Subscriptions.subscriber(who)
        subscription = Subscriptions.current(subscriber)

        render(conn, :index,
          plans: Subscriptions.pricing(),
          current: Subscriptions.plan(subscriber)["name"],
          trial?: Subscriptions.trial?(subscription),
          signed_in?: is_binary(subscriber)
        )
      end
    end
    '''
  end

  def pricing_html do
    ~S'''
    defmodule MyAppWeb.PricingHTML do
      use MyAppWeb, :html

      alias MyApp.Billing.Plans

      def index(assigns) do
        ~H"""
        <main data-generated="pricing" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
          <h1>Plans</h1>
          <p :if={!@signed_in?}><a href="/sign-in">Sign in</a> to subscribe.</p>
          <div style="display:flex;gap:1rem;flex-wrap:wrap">
            <section
              :for={plan <- @plans}
              id={"plan-#{plan["name"]}"}
              style="flex:1 1 14rem;border:1px solid #ddd;border-radius:.5rem;padding:1rem"
            >
              <h2>{Plans.title(plan)}</h2>
              <p :if={Plans.paid?(plan)}>
                {MyAppWeb.Checkout.price(plan["price"], Plans.currency(plan))} a {Plans.interval(plan)}{if Plans.per_member?(plan), do: " per member"}
              </p>
              <p :if={!Plans.paid?(plan)}>Free</p>
              <p :if={@current == plan["name"]}><strong>Your plan</strong></p>
              <ul>
                <li :for={{key, limit} <- plan["limits"] || %{}}>Up to {limit} {key}</li>
              </ul>
              <div :if={@signed_in? && Plans.paid?(plan) && @current != plan["name"]} style="display:flex;gap:.5rem;flex-wrap:wrap">
                <form method="post" action="/billing/subscribe">
                  <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                  <input type="hidden" name="plan" value={plan["name"]} />
                  <button type="submit">Subscribe</button>
                </form>
                <form :if={@trial? && Plans.trial_days(plan) > 0} method="post" action="/billing/trial">
                  <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                  <input type="hidden" name="plan" value={plan["name"]} />
                  <button type="submit">Start trial</button>
                </form>
              </div>
              <p :if={@trial? && Plans.trial_days(plan) > 0}>{Plans.trial_days(plan)} days free, no card needed.</p>
            </section>
          </div>
        </main>
        """
      end
    end
    '''
  end

  def billing_controller do
    ~S'''
    defmodule MyAppWeb.BillingController do
      use MyAppWeb, :controller

      alias MyApp.Billing.Subscriptions

      @no_page "Your bank asks you to confirm this payment, but gave no page to do it here. " <>
                 "Approve it in your bank's app if it asked you to, then come back to this page."

      def show(conn, _params), do: subscriber(conn, &page(&1, &2, []))

      def subscribe(conn, %{"plan" => plan}) do
        manager(conn, fn conn, subscriber ->
          conn |> go(Subscriptions.subscribe(subscriber, plan, origin(conn)), subscriber)
        end)
      end

      def trial(conn, %{"plan" => plan}) do
        manager(conn, fn conn, subscriber -> go(conn, Subscriptions.trial(subscriber, plan), subscriber) end)
      end

      def cancel(conn, _params) do
        manager(conn, fn conn, subscriber -> go(conn, Subscriptions.cancel(subscriber), subscriber) end)
      end

      def change(conn, %{"plan" => plan}) do
        manager(conn, fn conn, subscriber -> go(conn, Subscriptions.change(subscriber, plan), subscriber) end)
      end

      def return(conn, params) do
        subscriber(conn, fn conn, subscriber ->
          go(conn, Subscriptions.confirm_charge(subscriber, to_string(params["charge"])), subscriber)
        end)
      end

      def pay(conn, %{"id" => id}) do
        subscriber(conn, fn conn, subscriber ->
          case Subscriptions.pay_url(subscriber, id) do
            nil -> redirect(conn, to: "/billing")
            :no_page -> page(conn, subscriber, [@no_page])
            "/" <> _path = url -> redirect(conn, to: url)
            url -> redirect(conn, external: url)
          end
        end)
      end

      defp go(conn, {:redirect, "/" <> _path = url}, _subscriber), do: redirect(conn, to: url)
      defp go(conn, {:redirect, url}, _subscriber) when is_binary(url), do: redirect(conn, external: url)
      defp go(conn, {:redirect, _none}, subscriber), do: page(conn, subscriber, [@no_page])
      defp go(conn, {:error, message}, subscriber) when is_binary(message), do: page(conn, subscriber, [message])
      defp go(conn, {:error, _error}, subscriber), do: page(conn, subscriber, ["This could not be done. Please try again."])
      defp go(conn, _done, _subscriber), do: redirect(conn, to: "/billing")

      defp page(conn, subscriber, errors) do
        render(conn, :show,
          subscription: Subscriptions.current(subscriber),
          plan: Subscriptions.plan(subscriber),
          plans: Subscriptions.pricing(),
          receipts: Subscriptions.receipts(subscriber),
          notices: Enum.take(Subscriptions.notices(subscriber), 10),
          manager?: Subscriptions.manager?(conn.assigns.who),
          errors: errors
        )
      end

      defp subscriber(conn, act) do
        case Subscriptions.subscriber(conn.assigns[:who]) do
          nil -> redirect(conn, to: "/sign-in")
          subscriber -> act.(conn, subscriber)
        end
      end

      defp manager(conn, act) do
        subscriber(conn, fn conn, subscriber ->
          if Subscriptions.manager?(conn.assigns.who),
            do: act.(conn, subscriber),
            else: page(conn, subscriber, ["Only the owner can change this subscription."])
        end)
      end

      defp origin(conn) do
        scheme = forwarded(conn, "x-forwarded-proto") || Atom.to_string(conn.scheme)

        case forwarded(conn, "x-forwarded-host") do
          nil -> "#{scheme}://#{conn.host}#{port(scheme, conn.port)}"
          host -> "#{scheme}://#{host}"
        end
      end

      defp forwarded(conn, header) do
        case get_req_header(conn, header) do
          [value | _] -> value |> String.split(",") |> hd() |> String.trim()
          [] -> nil
        end
      end

      defp port("http", 80), do: ""
      defp port("https", 443), do: ""
      defp port(_scheme, port), do: ":#{port}"
    end
    '''
  end

  def billing_html do
    ~S'''
    defmodule MyAppWeb.BillingHTML do
      use MyAppWeb, :html

      alias MyApp.Billing.Plans

      def show(assigns) do
        ~H"""
        <main data-generated="billing" style="max-width:48rem;margin:2rem auto;padding:0 1rem">
          <h1>Billing</h1>
          <MyAppWeb.AuthHTML.errors errors={@errors} />
          <p id="billing-status">{status(@subscription, @plan)}</p>
          <div :if={@manager?} style="display:flex;gap:.5rem;flex-wrap:wrap">
            <form :if={cancellable?(@subscription)} method="post" action="/billing/cancel">
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <button type="submit">Cancel subscription</button>
            </form>
            <form
              :for={plan <- @plans}
              :if={Plans.paid?(plan) && plan["name"] != @plan["name"]}
              method="post"
              action={if running?(@subscription), do: "/billing/change", else: "/billing/subscribe"}
            >
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <input type="hidden" name="plan" value={plan["name"]} />
              <button type="submit">{if running?(@subscription), do: "Switch to", else: "Subscribe to"} {Plans.title(plan)}</button>
            </form>
            <a :if={!running?(@subscription)} href="/pricing">See the plans</a>
          </div>
          <section :if={@notices != []}>
            <h2>Messages</h2>
            <ul id="billing-notices">
              <li :for={notice <- @notices}>
                {notice.text} <a :if={notice.link && notice.link != "/billing"} href={notice.link}>Open</a>
              </li>
            </ul>
          </section>
          <section>
            <h2>Receipts</h2>
            <ul id="receipts">
              <li :for={charge <- @receipts}>
                {day(charge.paid_at)}: {MyAppWeb.Checkout.price(charge.amount, charge.currency)}, {charge.plan} plan
              </li>
            </ul>
            <p :if={@receipts == []}>No payments yet.</p>
          </section>
        </main>
        """
      end

      defp running?(%{state: state}), do: state in [:trialing, :active, :past_due]
      defp running?(_subscription), do: false

      defp cancellable?(%{cancel_at_period_end: false} = subscription), do: running?(subscription)
      defp cancellable?(_subscription), do: false

      defp status(%{state: :trialing} = s, plan),
        do: "Your #{Plans.title(plan)} trial runs until #{day(s.current_period_end)}."

      defp status(%{cancel_at_period_end: true, state: state} = s, plan) when state in [:active, :past_due],
        do: "Your #{Plans.title(plan)} plan is cancelled. It lasts until #{day(s.current_period_end)}, and nothing more is charged."

      defp status(%{state: :active, next_plan: next} = s, plan) when is_binary(next),
        do: "Your #{Plans.title(plan)} plan lasts until #{day(s.current_period_end)}, then moves to #{Plans.title(Plans.get(next) || %{"name" => next})}."

      defp status(%{state: :active} = s, plan),
        do: "Your #{Plans.title(plan)} plan renews on #{day(s.current_period_end)}."

      defp status(%{state: :past_due} = s, plan),
        do:
          "Your last payment for the #{Plans.title(plan)} plan did not go through. " <>
            "You keep the plan until #{day(AxonnPayments.Renewal.lapses_at(s.current_period_end))} while we retry."

      defp status(%{state: :lapsed}, plan),
        do: "Your subscription lapsed, so you are on the #{Plans.title(plan)} plan. Your records are kept."

      defp status(_subscription, plan), do: "You are on the #{Plans.title(plan)} plan."

      defp day(%DateTime{} = at), do: Calendar.strftime(at, "%B %-d, %Y")
      defp day(_at), do: ""
    end
    '''
  end

  def notice_component do
    ~S'''
    defmodule MyAppWeb.BillingNotice do
      @moduledoc "The banner that tells a subscriber their payment failed, their subscription lapsed or their trial ended."

      use Phoenix.Component

      alias MyApp.Billing.Subscriptions

      attr :who, :any, default: nil

      def banner(assigns) do
        assigns = assign(assigns, :notice, notice(assigns.who))

        ~H"""
        <aside
          :if={@notice}
          id="billing-notice"
          role="status"
          style="background:#fff4e5;border-bottom:1px solid #f0c36d;padding:.5rem 1rem;font-size:.875rem"
        >
          {@notice.text} <a href={@notice.link}>{@notice.label}</a>
        </aside>
        """
      end

      defp notice(who) do
        with subscriber when is_binary(subscriber) <- Subscriptions.subscriber(who),
             %{state: state} = subscription when state in [:past_due, :lapsed, :canceled] <-
               Subscriptions.current(subscriber) do
          latest = List.first(Subscriptions.notices(subscriber))
          shown(subscription, latest)
        else
          _nothing -> nil
        end
      rescue
        _unavailable -> nil
      end

      defp shown(%{state: :past_due}, %{kind: :action} = notice),
        do: %{text: notice.text, link: notice.link, label: "Confirm the payment"}

      defp shown(%{state: :past_due}, notice),
        do: %{text: text(notice, "Your last payment did not go through."), link: "/billing", label: "Update your payment"}

      defp shown(%{state: :lapsed}, notice),
        do: %{text: text(notice, "Your subscription lapsed."), link: "/billing", label: "Renew"}

      defp shown(%{state: :canceled}, %{kind: :trial_ended} = notice),
        do: %{text: notice.text, link: "/pricing", label: "Subscribe"}

      defp shown(_subscription, _notice), do: nil

      defp text(%{text: text}, _default), do: text
      defp text(_none, default), do: default
    end
    '''
  end

  def clock_controller do
    ~S'''
    defmodule MyAppWeb.FakeClockController do
      @moduledoc "Moves the fake provider's clock, so renewals can be tried without waiting. Only while the fake provider is on."

      use MyAppWeb, :controller

      alias AxonnPayments.Clock
      alias AxonnPayments.Providers.Fake

      @day 86_400

      def show(conn, _params) do
        if Fake.configured?(),
          do: render(conn, :show, now: Clock.now()),
          else: send_resp(conn, 404, "")
      end

      def create(conn, params) do
        if Fake.configured?() do
          days = if params["by"] == "month", do: 31, else: 1
          Clock.travel(days * @day)
          redirect(conn, to: "/payments/fake/clock")
        else
          send_resp(conn, 404, "")
        end
      end
    end
    '''
  end

  def clock_html do
    ~S'''
    defmodule MyAppWeb.FakeClockHTML do
      use MyAppWeb, :html

      def show(assigns) do
        ~H"""
        <main class="fake-clock" style="max-width:40rem;margin:2rem auto;padding:0 1rem">
          <h1>Test clock</h1>
          <p class="payment-notice test-mode" role="note">
            Test mode: renewals read this clock. It is now {Calendar.strftime(@now, "%B %-d, %Y %H:%M")} UTC.
          </p>
          <form method="post" action="/payments/fake/clock">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <input type="hidden" name="by" value="day" />
            <button type="submit">Move a day ahead</button>
          </form>
          <form method="post" action="/payments/fake/clock">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <input type="hidden" name="by" value="month" />
            <button type="submit">Move a month ahead</button>
          </form>
          <p>Renewals that come due run within a minute.</p>
        </main>
        """
      end
    end
    '''
  end

  def export_controller do
    ~S'''
    defmodule MyAppWeb.ExportController do
      @moduledoc "Every row of a table the signed-in person may read, as CSV, on any plan (`design/FR-341`)."

      use MyAppWeb, :controller

      def show(conn, %{"table" => table}) do
        with %{user: %{} = user} = who <- conn.assigns[:who],
             resource when not is_nil(resource) <- resource(table),
             {:ok, rows} <- Ash.read(resource, read_options(resource, user, who)) do
          fields = for attribute <- Ash.Resource.Info.public_attributes(resource), do: attribute.name

          conn
          |> put_resp_content_type("text/csv")
          |> put_resp_header("content-disposition", ~s(attachment; filename="#{table}.csv"))
          |> send_resp(200, csv([Enum.map(fields, &to_string/1) | Enum.map(rows, &row(&1, fields))]))
        else
          nil -> send_resp(conn, 404, "")
          %{} -> redirect(conn, to: "/sign-in")
          _refused -> send_resp(conn, 403, "")
        end
      end

      defp resource(table) do
        MyApp.Content
        |> Ash.Domain.Info.resources()
        |> Enum.find(&(AshPostgres.DataLayer.Info.table(&1) == table))
      end

      defp read_options(resource, user, who) do
        if Ash.Resource.Info.multitenancy_strategy(resource),
          do: [actor: user, tenant: Map.get(who, :organization_id)],
          else: [actor: user]
      end

      defp row(record, fields), do: Enum.map(fields, &cell(Map.get(record, &1)))

      defp cell(nil), do: ""
      defp cell(%DateTime{} = value), do: DateTime.to_iso8601(value)
      defp cell(value) when is_binary(value), do: value
      defp cell(value), do: to_string(value)

      defp csv(rows), do: Enum.map_join(rows, "", &(Enum.map_join(&1, ",", fn value -> escape(value) end) <> "\r\n"))

      defp escape(value) do
        if String.contains?(value, [",", "\"", "\n", "\r"]),
          do: "\"" <> String.replace(value, "\"", "\"\"") <> "\"",
          else: value
      end
    end
    '''
  end

  def subscribers_controller do
    ~S'''
    defmodule MyAppWeb.SubscribersController do
      @moduledoc "The owner's list of subscriptions."

      use MyAppWeb, :controller

      def index(conn, _params), do: render(conn, :index, subscriptions: MyApp.Billing.Subscriptions.all())
    end
    '''
  end

  def subscribers_html do
    ~S'''
    defmodule MyAppWeb.SubscribersHTML do
      use MyAppWeb, :html

      def index(assigns) do
        ~H"""
        <main data-generated="subscribers" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
          <h1>Subscriptions</h1>
          <p :if={@subscriptions == []}>Nobody has subscribed yet.</p>
          <table :if={@subscriptions != []}>
            <thead>
              <tr><th>Subscriber</th><th>Plan</th><th>State</th><th>Period ends</th><th>Failed payments</th></tr>
            </thead>
            <tbody>
              <tr :for={subscription <- @subscriptions}>
                <td>{subscription.subscriber_id}</td>
                <td>{subscription.plan}</td>
                <td>{subscription.state}</td>
                <td>{subscription.current_period_end && Calendar.strftime(subscription.current_period_end, "%Y-%m-%d")}</td>
                <td>{subscription.failures}</td>
              </tr>
            </tbody>
          </table>
        </main>
        """
      end
    end
    '''
  end

  @doc "The test that the owner sees every subscription and a visitor none."
  def subscribers_test do
    ~S'''
    defmodule MyAppWeb.SubscribersTest do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest
      import PhoenixTest
      import Plug.Conn, only: [put_req_header: 3]

      @endpoint MyAppWeb.Endpoint

      setup do
        :ok = Ecto.Adapters.SQL.Sandbox.checkout(MyApp.Repo)
        {:ok, conn: build_conn()}
      end

      test "the owner sees each subscription with its plan and state", %{conn: conn} do
        subscriber = Ash.UUID.generate()
        {:ok, subscription} = MyApp.Billing.Subscriptions.open(subscriber)

        subscription
        |> Ash.Changeset.for_update(:advance, %{to: :active, plan: "listed-plan"})
        |> Ash.update!(authorize?: false)

        conn
        |> put_req_header("authorization", Plug.BasicAuth.encode_basic_auth("owner", Application.fetch_env!(:my_app, :owner_password)))
        |> visit("/owner/subscribers")
        |> assert_has("tbody tr", text: subscriber)
        |> assert_has("tbody tr", text: "listed-plan")
        |> assert_has("tbody tr", text: "active")
      end

      test "a visitor is asked for the password before the subscriptions", %{conn: conn} do
        assert conn |> get("/owner/subscribers") |> response(401)
      end
    end
    '''
  end

  def routes do
    """

        get "/pricing", PricingController, :index
        get "/billing", BillingController, :show
        post "/billing/subscribe", BillingController, :subscribe
        post "/billing/trial", BillingController, :trial
        post "/billing/cancel", BillingController, :cancel
        post "/billing/change", BillingController, :change
        get "/billing/return", BillingController, :return
        get "/billing/pay/:id", BillingController, :pay
        get "/export/:table", ExportController, :show\
    """
  end

  def guide do
    """

    ## Subscriptions

    The plan's `"plans"` are on sale at `/pricing`; each subscriber (the
    organization, or the account without organizations) manages theirs at
    `/billing`. `MyApp.Billing.Plans` reads the plans from `.axonn/plan.json`
    when it compiles.

    - What a plan grants and allows is enforced on the server:
      `MyApp.Accounts.Checks.Entitled` on every scoped write and
      `MyApp.Accounts.Changes.Within` on creates, which counts with the
      subscriber's row locked. Never check a plan only in a page.
    - A refusal names the plan that allows the operation and links to
      `/pricing`, or to `/billing` to renew a lapsed subscription.
    - Renewals run from the `:renew` AshOban trigger on
      `MyApp.Billing.Subscription`; each period has one charge row and one
      provider key per attempt, so nothing is charged twice.
    - Records are never removed when a plan changes, is cancelled or lapses:
      they stay readable and exportable at `/export/<table>`.
    - With the fake provider, `/payments/fake/clock` moves the renewals
      clock ahead.
    """
  end
end
