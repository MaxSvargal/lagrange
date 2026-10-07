if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.AxonnPayments.Install do
    @example "mix igniter.install axonn_payments"
    @moduledoc """
    Adds one-off payments through Stripe Checkout: the `Order` resource in
    `<App>.Content` with an atomic `mark_paid`, `<App>.Payments`, the checkout,
    the confirmation page, the webhook at `/webhooks/stripe` with its raw-body
    reader, the owner's orders page and their tests on `AxonnPayments.Fake`.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds Stripe Checkout payments confirmed by Stripe"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnKit.app(igniter)
      prefix = AxonnKit.prefix(igniter)
      web_module = AxonnKit.web(igniter)
      web = inspect(web_module)
      dir = AxonnKit.web_dir(igniter)
      domain = AxonnKit.domain(igniter)
      repo = AxonnKit.repo(igniter)
      order = AxonnKit.resource(igniter, Order)
      line = AxonnKit.resource(igniter, OrderLine)
      payments = Module.concat(prefix, Payments)

      {cart?, igniter} =
        Igniter.Project.Module.module_exists(igniter, Module.concat(prefix, Cart))

      igniter
      |> Igniter.compose_task("axonn_kit.gen.backend", [])
      |> AxonnKit.create_module(line, order_line(line))
      |> AxonnKit.create_module(order, order(app, order, line, domain, repo))
      |> Ash.Domain.Igniter.add_resource_reference(domain, order)
      |> interface(domain, order, :place_order, "define :place_order, action: :place")
      |> interface(
        domain,
        order,
        :attach_order_session,
        "define :attach_order_session, action: :attach_session, args: [:stripe_session_id]"
      )
      |> interface(domain, order, :mark_order_paid, "define :mark_order_paid, action: :mark_paid")
      |> interface(domain, order, :get_order, "define :get_order, action: :read, get_by: [:id]")
      |> interface(
        domain,
        order,
        :get_order_by_session,
        "define :get_order_by_session, action: :by_session, args: [:session_id]"
      )
      |> interface(domain, order, :list_orders, "define :list_orders, action: :newest_first")
      |> AxonnKit.create_module(payments, payments(payments, domain, prefix, cart?))
      |> AxonnKit.create_module(Module.concat(web_module, Checkout), component(web))
      |> AxonnKit.create_module(
        Module.concat(web_module, CheckoutController),
        checkout_controller(web, payments, domain)
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, CheckoutLive),
        checkout_live(web, payments)
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, OrderConfirmationController),
        confirmation_controller(web, domain, payments)
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, OrderConfirmationHTML),
        confirmation_html(web)
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, StripeWebhookController),
        webhook_controller(web, payments)
      )
      |> AxonnKit.create_module(
        Module.concat(web_module, OrdersController),
        orders_controller(web, domain)
      )
      |> AxonnKit.create_module(Module.concat(web_module, OrdersHTML), orders_html(web))
      |> routes(web, dir)
      |> AxonnKit.insert(
        AxonnKit.module_path(igniter, Module.concat(web_module, OwnerHTML)),
        "/owner/orders",
        "<ul class=\"owner-pages\">\n",
        "<ul class=\"owner-pages\">\n    <li><a href=\"/owner/orders\">Orders</a></li>\n"
      )
      |> AxonnKit.insert(
        dir <> "/endpoint.ex",
        "AxonnPayments.BodyReader",
        "    parsers: [:urlencoded, :multipart, :json],\n",
        "    parsers: [:urlencoded, :multipart, :json],\n" <>
          "    body_reader: {AxonnPayments.BodyReader, :read_body, [\"/webhooks/stripe\"]},\n"
      )
      |> AxonnKit.create_once("config/runtime.exs", "import Config\n")
      |> AxonnKit.append("config/runtime.exs", "STRIPE_SECRET_KEY", """

      if config_env() != :test do
        config :axonn_payments,
          secret_key: System.get_env("STRIPE_SECRET_KEY"),
          webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")
      end
      """)
      |> AxonnKit.append("config/test.exs", "AxonnPayments.Fake", """

      config :axonn_payments,
        req_options: [plug: AxonnPayments.Fake],
        webhook_secret: "whsec_test_application"
      """)
      |> AxonnKit.create_module(
        Module.concat(web_module, CheckoutTest),
        test(app, web, inspect(repo)),
        :test
      )
    end

    defp interface(igniter, domain, resource, name, definition),
      do: Ash.Domain.Igniter.add_new_code_interface(igniter, domain, resource, name, definition)

    defp routes(igniter, web, dir) do
      igniter
      |> AxonnKit.insert(
        dir <> "/router.ex",
        "StripeWebhookController",
        ~s(  scope "/", #{web} do\n),
        """
          scope "/webhooks", #{web} do
            post "/stripe", StripeWebhookController, :create
          end

          scope "/", #{web} do
        """
      )
      |> AxonnKit.browser_routes("CheckoutController, :create", [
        ~s(live "/checkout", CheckoutLive),
        ~s(post "/checkout", CheckoutController, :create),
        ~s(get "/order-confirmation", OrderConfirmationController, :show)
      ])
      |> AxonnKit.insert(
        dir <> "/router.ex",
        "OrdersController, :index",
        "    get \"/\", OwnerController, :index\n",
        "    get \"/\", OwnerController, :index\n    get \"/orders\", OrdersController, :index\n"
      )
    end

    defp order_line(line) do
      """
      defmodule #{inspect(line)} do
        @moduledoc "One line of an order, as it was priced when the shopper checked out."

        use Ash.Resource, data_layer: :embedded

        attributes do
          attribute :name, :string, allow_nil?: false, public?: true
          attribute :unit_cents, :integer, allow_nil?: false, public?: true, constraints: [min: 0]
          attribute :quantity, :integer, allow_nil?: false, public?: true, constraints: [min: 1]
        end
      end
      """
    end

    defp order(app, order, line, domain, repo) do
      """
      defmodule #{inspect(order)} do
        @moduledoc \"\"\"
        What a shopper checked out. `:pending` until Stripe confirms its
        Checkout Session is paid; nothing the browser sends makes it `:paid`.
        `mark_paid` writes `paid_at` only on a pending order, in the one
        `UPDATE`, so two confirmations of one payment write one `paid_at`.
        \"\"\"

        use Ash.Resource,
          otp_app: :#{app},
          domain: #{inspect(domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "orders"
          repo #{inspect(repo)}
        end

        actions do
          defaults [:read]

          create :place do
            accept [:lines, :total_cents, :currency]
          end

          update :attach_session do
            accept [:stripe_session_id]
          end

          update :mark_paid do
            accept []
            change atomic_update(:paid_at, expr(if state == :pending, do: now(), else: paid_at))
            change set_attribute(:state, :paid)
          end

          read :newest_first do
            prepare build(sort: [inserted_at: :desc])
          end

          read :by_session do
            get? true
            argument :session_id, :string, allow_nil?: false
            filter expr(stripe_session_id == ^arg(:session_id))
          end
        end

        attributes do
          uuid_primary_key :id

          attribute :state, :atom do
            allow_nil? false
            public? true
            default :pending
            constraints one_of: [:pending, :paid]
          end

          attribute :lines, {:array, #{inspect(line)}} do
            allow_nil? false
            public? true
          end

          attribute :total_cents, :integer do
            allow_nil? false
            public? true
            constraints min: 0
          end

          attribute :currency, :string do
            allow_nil? false
            public? true
            default "usd"
          end

          attribute :stripe_session_id, :string, public?: true
          attribute :paid_at, :utc_datetime_usec, public?: true

          create_timestamp :inserted_at, public?: true
        end

        identities do
          identity :unique_stripe_session, [:stripe_session_id]
        end
      end
      """
    end

    defp payments(payments, domain, prefix, cart?) do
      domain = inspect(domain)

      lines =
        if cart? do
          """
            def lines(session) do
              case cart_lines(session["cart"]) do
                [] -> given_lines(session["checkout_lines"])
                lines -> lines
              end
            end

            defp cart_lines(cart) when is_map(cart) and map_size(cart) > 0 do
              for %{product: product, quantity: quantity} <- #{inspect(prefix)}.Cart.lines(cart) do
                %{
                  name: product.name,
                  unit_cents: product.price_cents,
                  quantity: quantity,
                  currency: product.currency
                }
              end
            end

            defp cart_lines(_none), do: []
          """
        else
          """
            def lines(session), do: given_lines(session["checkout_lines"])
          """
        end

      """
      defmodule #{inspect(payments)} do
        @moduledoc \"\"\"
        What the checkout charges and how an order becomes paid. Lines come
        from the visitor's session, which the server signs: the cart when
        there is one, or `:checkout_lines` a page of this application put
        there. Prices are never read from what the browser posts.
        \"\"\"

        alias AxonnPayments.Confirm

        @type line :: %{
                name: String.t(),
                unit_cents: non_neg_integer(),
                quantity: pos_integer(),
                currency: String.t()
              }

        @doc "Whether checkout takes payment: `:not_set_up`, `:test` or `:live`."
        defdelegate mode(), to: AxonnPayments.Stripe

        @doc "The lines the visitor's session holds."
        @spec lines(map()) :: [line()]
      #{lines}

        @doc "What `lines` cost together, in the smallest unit of their currency."
        def total_cents(lines), do: lines |> Enum.map(&(&1.unit_cents * &1.quantity)) |> Enum.sum()

        @doc "Whether `lines` are priced in more than one currency, which one payment cannot take."
        def mixed_currency?(lines), do: lines |> Enum.uniq_by(& &1.currency) |> length() > 1

        @doc "Places a pending order for `lines`, all priced in one currency."
        def place([]), do: {:error, :empty}

        def place([first | _] = lines) do
          if mixed_currency?(lines) do
            {:error, :mixed_currency}
          else
            #{domain}.place_order(%{
              lines: Enum.map(lines, &Map.take(&1, [:name, :unit_cents, :quantity])),
              total_cents: total_cents(lines),
              currency: first.currency
            })
          end
        end

        @doc "Confirms the Checkout Session `session_id` with Stripe."
        def confirm(session_id), do: Confirm.confirm(session_id, &mark_paid/2)

        @doc "Confirms the session a verified webhook event names."
        def confirm_event(event), do: Confirm.event(event, &mark_paid/2)

        defp mark_paid(order_id, _session) do
          with {:ok, id} <- Ecto.UUID.cast(order_id),
               {:ok, order} <- #{domain}.get_order(id) do
            #{domain}.mark_order_paid(order)
          else
            :error -> {:error, :not_found}
            {:error, reason} -> {:error, reason}
          end
        end

        defp given_lines(lines) when is_list(lines), do: Enum.flat_map(lines, &given_line/1)
        defp given_lines(_none), do: []

        defp given_line(%{} = line) do
          line = Map.new(line, fn {key, value} -> {to_string(key), value} end)

          with %{"name" => name, "unit_cents" => cents, "quantity" => quantity}
               when is_binary(name) and is_integer(cents) and cents >= 0 and is_integer(quantity) and
                      quantity > 0 <- line do
            [%{name: name, unit_cents: cents, quantity: quantity, currency: line["currency"] || "usd"}]
          else
            _malformed -> []
          end
        end

        defp given_line(_malformed), do: []
      end
      """
    end

    defp component(web) do
      """
      defmodule #{web}.Checkout do
        @moduledoc "The checkout's parts: the payment notice, the lines, the pay button and an order's status."

        use #{web}, :html

        @symbols %{"usd" => "$", "eur" => "€", "gbp" => "£"}

        @doc ~S'A price in the smallest unit of `currency`, as a shopper reads it: `"$129.50"`.'
        def price(cents, currency) do
          amount =
            "\#{div(cents, 100)}.\#{cents |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")}"

          case Map.fetch(@symbols, currency) do
            {:ok, symbol} -> symbol <> amount
            :error -> String.upcase(to_string(currency)) <> " " <> amount
          end
        end

        @doc "Says whether a payment here is real."
        attr :mode, :atom, required: true

        def notice(assigns) do
          ~H\"\"\"
          <p :if={@mode == :test} class="payment-notice test-mode" role="note">
            Test mode: no real payment is taken.
          </p>
          <p :if={@mode == :not_set_up} class="payment-notice not-set-up" role="note">
            Payments are not set up yet. Your order is kept.
          </p>
          \"\"\"
        end

        @doc "Lines with their prices and, unless `total` is false, the total."
        attr :lines, :list, required: true
        attr :currency, :string, default: "usd"
        attr :total, :boolean, default: true

        def lines(assigns) do
          ~H\"\"\"
          <p :if={@lines == []} class="checkout-empty">There is nothing to pay for.</p>
          <div :if={@lines != []} class="checkout-lines">
            <ul>
              <li :for={line <- @lines}>
                <span class="name">{line.name}</span>
                <span class="quantity">× {line.quantity}</span>
                <span class="price">{price(line.unit_cents * line.quantity, Map.get(line, :currency, @currency))}</span>
              </li>
            </ul>
            <p :if={@total} class="total">
              Total <strong>{price(Enum.sum(Enum.map(@lines, &(&1.unit_cents * &1.quantity))), @currency)}</strong>
            </p>
          </div>
          \"\"\"
        end

        @doc "The button that sends the shopper to Stripe's payment page. It posts to `/checkout`."
        attr :mode, :atom, required: true
        attr :lines, :list, required: true

        def pay_button(assigns) do
          ~H\"\"\"
          <form :if={@mode != :not_set_up and @lines != []} action="/checkout" method="post" class="pay">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <button type="submit">Pay</button>
          </form>
          \"\"\"
        end

        @doc "What happened to an order's payment."
        attr :status, :atom, required: true
        attr :order, :any, default: nil

        def order_status(assigns) do
          ~H\"\"\"
          <div :if={@status == :paid} class="order-status paid" role="status">
            <h2>Thank you. Your order is paid.</h2>
            <.lines :if={@order} lines={@order.lines} currency={@order.currency} />
          </div>
          <div :if={@status != :paid} class="order-status unpaid" role="status">
            <h2>The payment did not complete.</h2>
            <p><a href="/checkout">Back to checkout</a></p>
          </div>
          \"\"\"
        end
      end
      """
    end

    defp checkout_live(web, payments) do
      """
      defmodule #{web}.CheckoutLive do
        use #{web}, :live_view

        alias #{inspect(payments)}

        @impl true
        def mount(_params, session, socket) do
          lines = Payments.lines(session)

          {:ok,
           assign(socket,
             lines: lines,
             currency: lines |> List.first(%{}) |> Map.get(:currency, "usd"),
             mixed_currency: Payments.mixed_currency?(lines),
             mode: Payments.mode()
           )}
        end

        @impl true
        def render(assigns) do
          ~H\"\"\"
          <main class="checkout">
            <h1>Checkout</h1>
            <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">
              {Phoenix.Flash.get(@flash, :error)}
            </p>
            <#{web}.Checkout.notice mode={@mode} />
            <p :if={@mixed_currency} class="checkout-mixed-currency" role="alert">
              Your cart holds prices in more than one currency, and one payment takes only one.
              Remove the items in one currency to pay for the rest.
            </p>
            <#{web}.Checkout.lines lines={@lines} currency={@currency} total={not @mixed_currency} />
            <#{web}.Checkout.pay_button :if={not @mixed_currency} mode={@mode} lines={@lines} />
          </main>
          \"\"\"
        end
      end
      """
    end

    defp checkout_controller(web, payments, domain) do
      """
      defmodule #{web}.CheckoutController do
        @moduledoc \"\"\"
        Sends the shopper to Stripe Checkout for the lines their session holds.
        The order is placed `:pending` first, so its id is the session's
        `client_reference_id`.
        \"\"\"

        use #{web}, :controller

        require Logger

        alias #{inspect(payments)}

        def create(conn, _params) do
          with {:ok, order} <- Payments.place(Payments.lines(get_session(conn))),
               {:ok, session} <-
                 AxonnPayments.Stripe.create_session(
                   order,
                   origin(conn) <> "/order-confirmation?session_id={CHECKOUT_SESSION_ID}",
                   origin(conn) <> "/checkout"
                 ),
               {:ok, _order} <- #{inspect(domain)}.attach_order_session(order, session.id) do
            redirect(conn, external: session.url)
          else
            {:error, reason} when reason in [:empty, :mixed_currency] ->
              redirect(conn, to: "/checkout")

            {:error, :not_set_up} ->
              conn
              |> put_flash(:error, "Payments are not set up yet. Your order is kept.")
              |> redirect(to: "/checkout")

            {:error, reason} ->
              Logger.warning("checkout could not open a Stripe session: \#{inspect(reason)}")

              conn
              |> put_flash(:error, "The payment page could not be opened. Please try again.")
              |> redirect(to: "/checkout")
          end
        end

        defp origin(conn) do
          scheme = forwarded(conn, "x-forwarded-proto") || Atom.to_string(conn.scheme)

          case forwarded(conn, "x-forwarded-host") do
            nil -> "\#{scheme}://\#{conn.host}\#{port(scheme, conn.port)}"
            host -> "\#{scheme}://\#{host}"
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
        defp port(_scheme, port), do: ":\#{port}"
      end
      """
    end

    defp confirmation_controller(web, domain, payments) do
      """
      defmodule #{web}.OrderConfirmationController do
        @moduledoc "Where Stripe returns the shopper: asks Stripe whether the order is paid, then says so."

        use #{web}, :controller

        require Logger

        alias #{inspect(payments)}

        def show(conn, %{"session_id" => session_id}) when is_binary(session_id) do
          status =
            case Payments.confirm(session_id) do
              {:ok, status, _session} ->
                status

              {:error, reason} ->
                Logger.warning("the return page could not confirm \#{session_id}: \#{inspect(reason)}")
                :unknown
            end

          order =
            case #{inspect(domain)}.get_order_by_session(session_id) do
              {:ok, order} -> order
              {:error, _not_found} -> nil
            end

          conn =
            if status == :paid,
              do: conn |> delete_session(:cart) |> delete_session(:checkout_lines),
              else: conn

          render(conn, :show, status: status, order: order, mode: Payments.mode())
        end

        def show(conn, _params),
          do: render(conn, :show, status: :unpaid, order: nil, mode: Payments.mode())
      end
      """
    end

    defp confirmation_html(web) do
      """
      defmodule #{web}.OrderConfirmationHTML do
        use #{web}, :html

        def show(assigns) do
          ~H\"\"\"
          <main class="order-confirmation">
            <h1>Your order</h1>
            <#{web}.Checkout.notice mode={@mode} />
            <#{web}.Checkout.order_status status={@status} order={@order} />
          </main>
          \"\"\"
        end
      end
      """
    end

    defp webhook_controller(web, payments) do
      """
      defmodule #{web}.StripeWebhookController do
        @moduledoc \"\"\"
        Stripe's webhook: a request whose signature does not verify against
        `STRIPE_WEBHOOK_SECRET` is answered 400 and changes nothing; a verified
        event's session is confirmed with Stripe.
        \"\"\"

        use #{web}, :controller

        require Logger

        alias #{inspect(payments)}

        def create(conn, _params) do
          body = conn.assigns[:raw_body] || ""
          signature = conn |> get_req_header("stripe-signature") |> List.first()
          secret = Application.get_env(:axonn_payments, :webhook_secret)

          case AxonnPayments.Webhook.verify(body, signature, secret) do
            {:ok, event} ->
              case Payments.confirm_event(event) do
                {:error, reason} ->
                  Logger.warning("a Stripe event could not be confirmed: \#{inspect(reason)}")
                  send_resp(conn, 500, "")

                _confirmed_or_ignored ->
                  send_resp(conn, 200, "")
              end

            {:error, reason} ->
              Logger.warning("a Stripe webhook request was refused: \#{inspect(reason)}")
              send_resp(conn, 400, "")
          end
        end
      end
      """
    end

    defp orders_controller(web, domain) do
      """
      defmodule #{web}.OrdersController do
        use #{web}, :controller

        def index(conn, _params),
          do: render(conn, :index, orders: #{inspect(domain)}.list_orders!())
      end
      """
    end

    defp orders_html(web) do
      """
      defmodule #{web}.OrdersHTML do
        use #{web}, :html

        def index(assigns) do
          ~H\"\"\"
          <main>
            <h1>Orders</h1>
            <p :if={@orders == []} class="orders-empty">No order yet.</p>
            <table :if={@orders != []} class="orders">
              <thead>
                <tr><th>Placed</th><th>Items</th><th>Total</th><th>State</th></tr>
              </thead>
              <tbody>
                <tr :for={order <- @orders} data-state={order.state}>
                  <td>{Calendar.strftime(order.inserted_at, "%Y-%m-%d %H:%M")}</td>
                  <td>{Enum.map_join(order.lines, ", ", &"\#{&1.name} × \#{&1.quantity}")}</td>
                  <td>{#{web}.Checkout.price(order.total_cents, order.currency)}</td>
                  <td class="state">{order.state}</td>
                </tr>
              </tbody>
            </table>
          </main>
          \"\"\"
        end
      end
      """
    end

    defp test(app, web, repo) do
      """
      defmodule #{web}.CheckoutTest do
        use ExUnit.Case, async: false

        import Phoenix.ConnTest
        import Plug.Conn, only: [put_req_header: 3]

        alias AxonnPayments.Fake

        @endpoint #{web}.Endpoint
        @lines [%{"name" => "Enamel Mug", "unit_cents" => 1800, "quantity" => 2, "currency" => "usd"}]

        setup do
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(#{repo})
          Ecto.Adapters.SQL.Sandbox.mode(#{repo}, {:shared, self()})
          Application.put_env(:axonn_payments, :secret_key, "sk_test_application")
          on_exit(fn -> Application.delete_env(:axonn_payments, :secret_key) end)
          :ok
        end

        defp checkout! do
          conn =
            build_conn()
            |> init_test_session(checkout_lines: @lines)
            |> post("/checkout")

          assert "https://checkout.stripe.com/" <> _ = redirected_to(conn, 302)
          List.last(Fake.sessions())
        end

        defp order(session_id) do
          %{rows: [[state, paid_at]]} =
            #{repo}.query!(
              "select state, paid_at from orders where stripe_session_id = $1",
              [session_id]
            )

          {state, paid_at}
        end

        defp webhook(body, signature) do
          build_conn()
          |> put_req_header("content-type", "application/json")
          |> put_req_header("stripe-signature", signature)
          |> post("/webhooks/stripe", body)
        end

        test "the checkout says a test key takes no real payment" do
          html =
            build_conn() |> init_test_session(checkout_lines: @lines) |> get("/checkout") |> html_response(200)

          assert html =~ "no real payment is taken"
          assert html =~ "$36.00"
        end

        test "without a key the checkout says payments are not set up and keeps the order" do
          Application.delete_env(:axonn_payments, :secret_key)
          conn = build_conn() |> init_test_session(checkout_lines: @lines) |> post("/checkout")

          assert redirected_to(conn, 302) == "/checkout"
          assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "not set up"
          assert %{rows: [[1]]} = #{repo}.query!("select count(*) from orders")
        end

        test "a paid session's return page marks the order paid" do
          session = checkout!()
          Fake.pay(session["id"])

          html = build_conn() |> get("/order-confirmation?session_id=\#{session["id"]}") |> html_response(200)

          assert html =~ "Your order is paid"
          assert {"paid", %NaiveDateTime{}} = order(session["id"])
        end

        test "an unpaid session's return page leaves the order pending" do
          session = checkout!()
          html = build_conn() |> get("/order-confirmation?session_id=\#{session["id"]}") |> html_response(200)

          assert html =~ "did not complete"
          assert {"pending", nil} = order(session["id"])
        end

        test "a signed webhook event pays the order after the shopper left" do
          session = checkout!()
          Fake.pay(session["id"])
          {body, signature} = Fake.event(session["id"])

          assert webhook(body, signature) |> response(200)
          assert {"paid", %NaiveDateTime{}} = order(session["id"])
        end

        test "the webhook and the return page confirming one order write one paid_at" do
          session = checkout!()
          Fake.pay(session["id"])
          {body, signature} = Fake.event(session["id"])

          assert webhook(body, signature) |> response(200)
          {"paid", paid_at} = order(session["id"])

          assert build_conn() |> get("/order-confirmation?session_id=\#{session["id"]}") |> html_response(200) =~ "Your order is paid"
          assert {"paid", ^paid_at} = order(session["id"])
        end

        test "a forged signature is answered 400 and changes no order" do
          session = checkout!()
          Fake.pay(session["id"])
          {body, _signature} = Fake.event(session["id"])
          {_body, forged} = Fake.event(session["id"], secret: "whsec_forged")

          assert webhook(body, forged) |> response(400)
          assert {"pending", nil} = order(session["id"])
        end

        test "a cart mixing currencies is not charged, and the checkout says why" do
          lines = [hd(@lines), %{"name" => "Teapot", "unit_cents" => 4000, "quantity" => 1, "currency" => "eur"}]

          html = build_conn() |> init_test_session(checkout_lines: lines) |> get("/checkout") |> html_response(200)
          assert html =~ "more than one currency"
          refute html =~ ~s(action="/checkout")

          sessions = length(Fake.sessions())
          conn = build_conn() |> init_test_session(checkout_lines: lines) |> post("/checkout")
          assert redirected_to(conn, 302) == "/checkout"
          assert length(Fake.sessions()) == sessions
          assert %{rows: [[0]]} = #{repo}.query!("select count(*) from orders")
        end

        test "a paid session for another application's order is answered 200 and changes nothing" do
          for order_id <- [Ecto.UUID.generate(), "another-app-order-7"] do
            {:ok, %{id: id}} =
              AxonnPayments.Stripe.create_session(
                %{id: order_id, currency: "usd", lines: [%{name: "Elsewhere", unit_cents: 500, quantity: 1}]},
                "https://elsewhere.test/done",
                "https://elsewhere.test/checkout"
              )

            Fake.pay(id)
            {body, signature} = Fake.event(id)

            assert webhook(body, signature) |> response(200)
          end

          assert %{rows: [[0]]} = #{repo}.query!("select count(*) from orders")
        end

        test "the owner reads orders and their state" do
          checkout!()
          password = Application.fetch_env!(:#{app}, :owner_password)

          html =
            build_conn()
            |> put_req_header("authorization", Plug.BasicAuth.encode_basic_auth("owner", password))
            |> get("/owner/orders")
            |> html_response(200)

          assert html =~ "Enamel Mug × 2"
          assert html =~ "pending"
        end
      end
      """
    end
  end
end
