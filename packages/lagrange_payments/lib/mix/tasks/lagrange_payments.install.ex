if Code.ensure_loaded?(Igniter) and Code.ensure_loaded?(LagrangeGen) do
  defmodule Mix.Tasks.LagrangePayments.Install do
    use Boundary, classify_to: LagrangePayments
    @example "mix igniter.install lagrange_payments"
    @moduledoc """
    Adds one-off payments through the providers `PaymentProviders.Provider`
    offers: the `Order` resource in `<App>.Content` with an atomic
    `mark_paid`, `<App>.Payments`, the checkout with a choice of provider,
    the confirmation page, the notification route
    `/payments/:provider/webhook` (and `/webhooks/stripe`) with its raw-body
    reader, the owner's orders page and their tests on `PaymentProviders.Fake`.

    An application whose `<App>.Payments` predates the providers keeps its
    checkout; its orders gain the provider fields, backfilled from
    `stripe_session_id`.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds payments confirmed by the provider that took them"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      names = names(igniter)
      {exists?, igniter} = Igniter.Project.Module.module_exists(igniter, names.payments)

      legacy? =
        exists? and
          not LagrangeGen.contains?(
            igniter,
            LagrangeGen.module_path(igniter, names.payments),
            "PaymentProviders.Notification"
          )

      igniter = Igniter.compose_task(igniter, "lagrange_gen.gen.backend", [])

      if legacy?, do: upgrade(igniter, names), else: install(igniter, names)
    end

    defp names(igniter) do
      prefix = LagrangeGen.prefix(igniter)
      web_module = LagrangeGen.web(igniter)

      %{
        app: LagrangeGen.app(igniter),
        prefix: prefix,
        web_module: web_module,
        web: inspect(web_module),
        dir: LagrangeGen.web_dir(igniter),
        domain: LagrangeGen.domain(igniter),
        repo: LagrangeGen.repo(igniter),
        order: LagrangeGen.resource(igniter, Order),
        line: LagrangeGen.resource(igniter, OrderLine),
        refund: LagrangeGen.resource(igniter, OrderRefund),
        number: LagrangeGen.resource(igniter, OrderNumber),
        payments: Module.concat(prefix, Payments),
        numbers: Module.concat(prefix, Payments.OrderNumbers),
        sweep: Module.concat(prefix, Payments.Sweep)
      }
    end

    defp install(igniter, n) do
      {cart?, igniter} =
        Igniter.Project.Module.module_exists(igniter, Module.concat(n.prefix, Cart))

      web = n.web

      igniter
      |> LagrangeGen.create_module(n.line, template(igniter, "order_line.ex"))
      |> LagrangeGen.create_module(
        n.order,
        igniter |> template("order.ex") |> String.replace("    MY_APP_BACKFILL\n", backfill())
      )
      |> LagrangeGen.create_module(n.refund, template(igniter, "order_refund.ex"))
      |> LagrangeGen.create_module(n.number, template(igniter, "order_number.ex"))
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.order)
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.refund)
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.number)
      |> interfaces(n)
      |> LagrangeGen.create_module(n.payments, template(igniter, "payments.ex", cart?: cart?))
      |> LagrangeGen.create_module(n.numbers, template(igniter, "order_numbers.ex"))
      |> LagrangeGen.create_module(n.sweep, template(igniter, "sweep.ex"))
      |> LagrangeGen.insert(
        "lib/#{n.app}/application.ex",
        "Payments.Sweep",
        "#{inspect(n.repo)},\n",
        "#{inspect(n.repo)},\n      #{inspect(n.sweep)},\n"
      )
      |> LagrangeGen.insert(
        "config/config.exs",
        "order_numbers:",
        ~S|import_config "#{config_env()}.exs"|,
        """
        config :payment_providers,
          order_numbers: #{inspect(n.numbers)},
          app_name: #{inspect(inspect(n.prefix))}

        import_config "\#{config_env()}.exs"\
        """
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, Checkout),
        template(igniter, "web/checkout.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutController),
        template(igniter, "web/checkout_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutLive),
        template(igniter, "web/checkout_live.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrderConfirmationController),
        template(igniter, "web/confirmation_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrderConfirmationHTML),
        template(igniter, "web/confirmation_html.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentNotificationController),
        template(igniter, "web/notification_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, FakePaymentController),
        template(igniter, "web/fake_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, FakePaymentHTML),
        template(igniter, "web/fake_html.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrdersController),
        template(igniter, "web/orders_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrdersHTML),
        template(igniter, "web/orders_html.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentSettingsController),
        template(igniter, "web/settings_controller.ex")
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentSettingsHTML),
        template(igniter, "web/settings_html.ex")
      )
      |> routes(web, n.dir)
      |> LagrangeGen.insert(
        LagrangeGen.module_path(igniter, Module.concat(n.web_module, OwnerHTML)),
        "/owner/orders",
        "<ul class=\"owner-pages\">\n",
        "<ul class=\"owner-pages\">\n    <li><a href=\"/owner/orders\">Orders</a></li>\n" <>
          "    <li><a href=\"/owner/payments\">Payments</a></li>\n"
      )
      |> LagrangeGen.insert(
        n.dir <> "/endpoint.ex",
        "PaymentProviders.BodyReader",
        "    pass: [\"*/*\"],\n",
        "    body_reader:\n" <>
          "      {PaymentProviders.BodyReader, :read_body, [[\"/webhooks/stripe\", \"/payments/*/webhook\"]]},\n" <>
          "    pass: [\"*/*\"],\n"
      )
      |> LagrangeGen.create_once("config/runtime.exs", "import Config\n")
      |> LagrangeGen.append("config/runtime.exs", "STRIPE_SECRET_KEY", """

      if config_env() != :test do
        config :payment_providers,
          secret_key: System.get_env("STRIPE_SECRET_KEY"),
          webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "YOOKASSA_SHOP_ID", """

      if config_env() != :test do
        config :payment_providers,
          yookassa: [
            shop_id: System.get_env("YOOKASSA_SHOP_ID"),
            secret_key: System.get_env("YOOKASSA_SECRET_KEY"),
            vat_code: System.get_env("YOOKASSA_VAT_CODE")
          ]
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "AMERIABANK_CLIENT_ID", """

      if config_env() != :test do
        config :payment_providers,
          ameriabank: [
            client_id: System.get_env("AMERIABANK_CLIENT_ID"),
            username: System.get_env("AMERIABANK_USERNAME"),
            password: System.get_env("AMERIABANK_PASSWORD"),
            mode: System.get_env("AMERIABANK_MODE"),
            bindings: System.get_env("AMERIABANK_BINDINGS"),
            language: System.get_env("AMERIABANK_LANGUAGE"),
            currencies: System.get_env("AMERIABANK_CURRENCIES")
          ]
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "TOCHKA_JWT", """

      if config_env() != :test do
        config :payment_providers,
          tochka: [
            jwt: System.get_env("TOCHKA_JWT"),
            customer_code: System.get_env("TOCHKA_CUSTOMER_CODE"),
            merchant_id: System.get_env("TOCHKA_MERCHANT_ID"),
            vat_type: System.get_env("TOCHKA_VAT_TYPE")
          ]
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "PAYMENT_PROVIDERS", """

      if config_env() != :test do
        config :payment_providers,
          providers: System.get_env("PAYMENT_PROVIDERS"),
          fake: config_env() == :dev or System.get_env("PAYMENTS_FAKE") == "true"
      end
      """)
      |> LagrangeGen.append("config/test.exs", "PaymentProviders.Fake", """

      config :payment_providers,
        req_options: [plug: PaymentProviders.Fake],
        webhook_secret: "whsec_test_application"
      """)
      |> LagrangeGen.append("config/test.exs", "Payments.Sweep", """

      config :#{n.app}, #{inspect(n.sweep)}, enabled: false
      """)
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutTest),
        template(igniter, "web/checkout_test.exs"),
        :test
      )
    end

    defp upgrade(igniter, n) do
      igniter
      |> Ash.Resource.Igniter.add_new_attribute(
        n.order,
        :provider,
        "attribute :provider, :string, public?: true"
      )
      |> Ash.Resource.Igniter.add_new_attribute(
        n.order,
        :provider_ref,
        "attribute :provider_ref, :string, public?: true"
      )
      |> Ash.Resource.Igniter.add_new_attribute(n.order, :attempt, """
      attribute :attempt, :integer do
        allow_nil? false
        public? true
        default 1
        constraints min: 1
      end
      """)
      |> Ash.Resource.Igniter.add_new_attribute(
        n.order,
        :email,
        "attribute :email, :string, public?: true"
      )
      |> LagrangeGen.insert(
        LagrangeGen.module_path(igniter, n.order),
        "provider_from_stripe_session",
        "    repo #{inspect(n.repo)}\n",
        "    repo #{inspect(n.repo)}\n\n" <> backfill()
      )
      |> Igniter.add_notice(
        "#{inspect(n.payments)} predates payment providers: its orders now record " <>
          "their provider, and its checkout stays on Stripe until it is rebuilt on " <>
          "PaymentProviders.Notification."
      )
    end

    defp template(igniter, file, flags \\ []) do
      LagrangeGen.spell(igniter, LagrangeGen.Template.read(:lagrange_payments, file, flags))
    end

    defp backfill do
      """
          custom_statements do
            statement :provider_from_stripe_session do
              up "UPDATE orders SET provider = 'stripe', provider_ref = stripe_session_id WHERE stripe_session_id IS NOT NULL AND provider IS NULL"
              down "SELECT 1"
            end
          end
      """
    end

    defp interfaces(igniter, n) do
      [
        place_order: "define :place_order, action: :place",
        start_order_payment: "define :start_order_payment, action: :start_payment",
        mark_order_paid:
          "define :mark_order_paid, action: :mark_paid, args: [:provider, :provider_ref]",
        get_order: "define :get_order, action: :read, get_by: [:id]",
        get_order_by_session:
          "define :get_order_by_session, action: :by_session, args: [:session_id]",
        get_order_by_payment:
          "define :get_order_by_payment, action: :by_payment, args: [:provider, :ref]",
        get_order_by_checkout:
          "define :get_order_by_checkout, action: :by_checkout, args: [:token]",
        list_orders: "define :list_orders, action: :newest_first",
        list_unsettled_orders: "define :list_unsettled_orders, action: :unsettled, args: [:now]",
        schedule_order_check: "define :schedule_order_check, action: :schedule_check"
      ]
      |> Enum.reduce(igniter, fn {name, definition}, igniter ->
        Ash.Domain.Igniter.add_new_code_interface(igniter, n.domain, n.order, name, definition)
      end)
      |> then(fn igniter ->
        [
          request_refund: "define :request_refund, action: :request",
          record_refund: "define :record_refund, action: :record",
          get_refund: "define :get_refund, action: :numbered, args: [:order_id, :n]",
          list_pending_refunds: "define :list_pending_refunds, action: :pending"
        ]
        |> Enum.reduce(igniter, fn {name, definition}, igniter ->
          Ash.Domain.Igniter.add_new_code_interface(igniter, n.domain, n.refund, name, definition)
        end)
      end)
      |> then(fn igniter ->
        [
          take_order_number: "define :take_order_number, action: :take",
          current_order_number: "define :current_order_number, action: :current, args: [:key]"
        ]
        |> Enum.reduce(igniter, fn {name, definition}, igniter ->
          Ash.Domain.Igniter.add_new_code_interface(igniter, n.domain, n.number, name, definition)
        end)
      end)
    end

    defp routes(igniter, web, dir) do
      igniter
      |> LagrangeGen.insert(
        dir <> "/router.ex",
        "PaymentNotificationController",
        ~s(  scope "/", #{web} do\n),
        """
          scope "/", #{web} do
            post "/payments/:provider/webhook", PaymentNotificationController, :create
            post "/webhooks/stripe", PaymentNotificationController, :stripe
          end

          scope "/", #{web} do
        """
      )
      |> LagrangeGen.browser_routes("CheckoutController, :create", [
        ~s(live "/checkout", CheckoutLive),
        ~s(post "/checkout", CheckoutController, :create),
        ~s(get "/order-confirmation", OrderConfirmationController, :show),
        ~s(get "/payments/fake/:ref", FakePaymentController, :show),
        ~s(post "/payments/fake/:ref", FakePaymentController, :create)
      ])
      |> LagrangeGen.insert(
        dir <> "/router.ex",
        "OrdersController, :index",
        "    get \"/\", OwnerController, :index\n",
        "    get \"/\", OwnerController, :index\n" <>
          "    get \"/orders\", OrdersController, :index\n" <>
          "    post \"/orders/:id/refund\", OrdersController, :refund\n" <>
          "    get \"/payments\", PaymentSettingsController, :show\n"
      )
    end
  end
end
