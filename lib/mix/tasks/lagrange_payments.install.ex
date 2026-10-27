if Code.ensure_loaded?(Igniter) and Code.ensure_loaded?(LagrangeGen) do
  defmodule Mix.Tasks.LagrangePayments.Install do
    use Boundary, classify_to: LagrangePayments
    @example "mix igniter.install lagrange_payments"
    @moduledoc """
    Adds one-off payments through the providers `LagrangePayments.Provider`
    offers: the `Order` resource in `<App>.Content` with an atomic
    `mark_paid`, `<App>.Payments`, the checkout with a choice of provider,
    the confirmation page, the notification route
    `/payments/:provider/webhook` (and `/webhooks/stripe`) with its raw-body
    reader, the owner's orders page and their tests on `LagrangePayments.Fake`.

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
            "LagrangePayments.Notification"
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
      |> LagrangeGen.create_module(n.line, order_line(n.line))
      |> LagrangeGen.create_module(n.order, order(n))
      |> LagrangeGen.create_module(n.refund, order_refund(n))
      |> LagrangeGen.create_module(n.number, order_number(n))
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.order)
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.refund)
      |> Ash.Domain.Igniter.add_resource_reference(n.domain, n.number)
      |> interfaces(n)
      |> LagrangeGen.create_module(n.payments, payments(n, cart?))
      |> LagrangeGen.create_module(n.numbers, order_numbers(n))
      |> LagrangeGen.create_module(n.sweep, sweep(n))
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
        config :lagrange_payments,
          order_numbers: #{inspect(n.numbers)},
          app_name: #{inspect(inspect(n.prefix))}

        import_config "\#{config_env()}.exs"\
        """
      )
      |> LagrangeGen.create_module(Module.concat(n.web_module, Checkout), component(web))
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutController),
        checkout_controller(web, n.payments)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutLive),
        checkout_live(web, n.payments)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrderConfirmationController),
        confirmation_controller(web, n.payments)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrderConfirmationHTML),
        confirmation_html(web)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentNotificationController),
        notification_controller(web, n.payments)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, FakePaymentController),
        fake_controller(web, n.payments)
      )
      |> LagrangeGen.create_module(Module.concat(n.web_module, FakePaymentHTML), fake_html(web))
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, OrdersController),
        orders_controller(web, n.domain, n.payments)
      )
      |> LagrangeGen.create_module(Module.concat(n.web_module, OrdersHTML), orders_html(web))
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentSettingsController),
        settings_controller(web)
      )
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, PaymentSettingsHTML),
        settings_html(web)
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
        "LagrangePayments.BodyReader",
        "    pass: [\"*/*\"],\n",
        "    body_reader:\n" <>
          "      {LagrangePayments.BodyReader, :read_body, [[\"/webhooks/stripe\", \"/payments/*/webhook\"]]},\n" <>
          "    pass: [\"*/*\"],\n"
      )
      |> LagrangeGen.create_once("config/runtime.exs", "import Config\n")
      |> LagrangeGen.append("config/runtime.exs", "STRIPE_SECRET_KEY", """

      if config_env() != :test do
        config :lagrange_payments,
          secret_key: System.get_env("STRIPE_SECRET_KEY"),
          webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "YOOKASSA_SHOP_ID", """

      if config_env() != :test do
        config :lagrange_payments,
          yookassa: [
            shop_id: System.get_env("YOOKASSA_SHOP_ID"),
            secret_key: System.get_env("YOOKASSA_SECRET_KEY"),
            vat_code: System.get_env("YOOKASSA_VAT_CODE")
          ]
      end
      """)
      |> LagrangeGen.append("config/runtime.exs", "AMERIABANK_CLIENT_ID", """

      if config_env() != :test do
        config :lagrange_payments,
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
      |> LagrangeGen.append("config/runtime.exs", "PAYMENT_PROVIDERS", """

      if config_env() != :test do
        config :lagrange_payments,
          providers: System.get_env("PAYMENT_PROVIDERS"),
          fake: config_env() == :dev or System.get_env("PAYMENTS_FAKE") == "true"
      end
      """)
      |> LagrangeGen.append("config/test.exs", "LagrangePayments.Fake", """

      config :lagrange_payments,
        req_options: [plug: LagrangePayments.Fake],
        webhook_secret: "whsec_test_application"
      """)
      |> LagrangeGen.append("config/test.exs", "Payments.Sweep", """

      config :#{n.app}, #{inspect(n.sweep)}, enabled: false
      """)
      |> LagrangeGen.create_module(
        Module.concat(n.web_module, CheckoutTest),
        test(n.app, web, inspect(n.repo), inspect(n.payments)),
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
          "LagrangePayments.Notification."
      )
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

    defp order(n) do
      """
      defmodule #{inspect(n.order)} do
        @moduledoc \"\"\"
        What a shopper checked out. `:pending` until its provider reports a
        payment that succeeded for the order's total; nothing the browser
        sends makes it `:paid`. `mark_paid` writes `paid_at` only on a pending
        order, in the one `UPDATE`, so two confirmations of one payment write
        one `paid_at`. `checkout_token` is the checkout form that placed it, so
        a form submitted twice pays one order.
        \"\"\"

        use Ash.Resource,
          otp_app: :#{n.app},
          domain: #{inspect(n.domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "orders"
          repo #{inspect(n.repo)}

      #{backfill()}
        end

        actions do
          defaults [:read]

          create :place do
            description "Places a pending order for the lines a checkout form submitted."
            accept [:lines, :total_cents, :currency, :email, :checkout_token]
          end

          update :start_payment do
            description "Records the payment a provider opened for the order."
            accept [
              :provider,
              :provider_ref,
              :payment_url,
              :attempt,
              :stripe_session_id,
              :payment_started_at,
              :next_check_at,
              :earlier_refs
            ]
          end

          update :schedule_check do
            description "Records when the order's payments and refunds are next asked about."
            accept [:next_check_at, :earlier_refs]
          end

          update :mark_paid do
            description "Marks a pending order paid by the payment that paid it."
            accept []
            argument :provider, :string, allow_nil?: false
            argument :provider_ref, :string, allow_nil?: false
            change atomic_update(:paid_at, expr(if state == :pending, do: now(), else: paid_at))
            change atomic_update(:provider, expr(if state == :pending, do: ^arg(:provider), else: provider))

            change atomic_update(
                     :provider_ref,
                     expr(if state == :pending, do: ^arg(:provider_ref), else: provider_ref)
                   )

            change set_attribute(:state, :paid)
          end

          read :newest_first do
            description "Every order, the newest first."
            prepare build(sort: [inserted_at: :desc])
          end

          read :by_session do
            description "The order a Stripe Checkout Session was opened for."
            get? true
            argument :session_id, :string, allow_nil?: false
            filter expr(stripe_session_id == ^arg(:session_id))
          end

          read :by_payment do
            description "The order whose current payment is the provider's `ref`."
            get? true
            argument :provider, :string, allow_nil?: false
            argument :ref, :string, allow_nil?: false

            filter expr(
                     (provider == ^arg(:provider) and provider_ref == ^arg(:ref)) or
                       (^arg(:provider) == "stripe" and stripe_session_id == ^arg(:ref))
                   )
          end

          read :unsettled do
            description "Orders whose payments or refunds are due to be asked about again."
            argument :now, :utc_datetime_usec, allow_nil?: false
            filter expr(not is_nil(next_check_at) and next_check_at <= ^arg(:now))
            prepare build(sort: [next_check_at: :asc], load: [:refunds])
          end

          read :by_checkout do
            description "The order a checkout form placed."
            get? true
            argument :token, :string, allow_nil?: false
            filter expr(checkout_token == ^arg(:token))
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

          attribute :lines, {:array, #{inspect(n.line)}} do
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

          attribute :email, :string, public?: true
          attribute :provider, :string, public?: true
          attribute :provider_ref, :string, public?: true

          attribute :attempt, :integer do
            allow_nil? false
            public? true
            default 1
            constraints min: 1
          end

          attribute :payment_url, :string
          attribute :checkout_token, :string
          attribute :stripe_session_id, :string, public?: true
          attribute :paid_at, :utc_datetime_usec, public?: true
          attribute :payment_started_at, :utc_datetime_usec
          attribute :next_check_at, :utc_datetime_usec

          attribute :earlier_refs, {:array, :map} do
            allow_nil? false
            default []
          end

          create_timestamp :inserted_at, public?: true
        end

        relationships do
          has_many :refunds, #{inspect(n.refund)}
        end

        aggregates do
          sum :refunded_cents, :refunds, :amount_cents do
            filter expr(state != :canceled)
            default 0
          end

          count :refund_count, :refunds
        end

        identities do
          identity :unique_stripe_session, [:stripe_session_id]
          identity :unique_payment, [:provider, :provider_ref]
          identity :unique_checkout, [:checkout_token]
        end
      end
      """
    end

    defp order_number(n) do
      """
      defmodule #{inspect(n.number)} do
        @moduledoc \"\"\"
        The order numbers a provider that keys payments by an integer takes
        (`design/FR-433`): one per key and generation, and a number once
        taken is never taken again.
        \"\"\"

        use Ash.Resource,
          otp_app: :#{n.app},
          domain: #{inspect(n.domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "order_numbers"
          repo #{inspect(n.repo)}
        end

        actions do
          defaults [:read]

          create :take do
            description "Takes `number` for generation `generation` of `key`."
            accept [:key, :generation, :number]
          end

          read :current do
            description "The key's newest number."
            get? true
            argument :key, :string, allow_nil?: false
            filter expr(key == ^arg(:key))
            prepare build(sort: [generation: :desc], limit: 1)
          end
        end

        attributes do
          uuid_primary_key :id
          attribute :key, :string, allow_nil?: false, public?: true

          attribute :generation, :integer do
            allow_nil? false
            public? true
            constraints min: 0
          end

          attribute :number, :integer do
            allow_nil? false
            public? true
            constraints min: 1, max: 2_147_483_647
          end

          create_timestamp :taken_at, public?: true
        end

        identities do
          identity :unique_number, [:number]
          identity :one_number_per_generation, [:key, :generation]
        end
      end
      """
    end

    defp order_numbers(n) do
      domain = inspect(n.domain)

      """
      defmodule #{inspect(n.numbers)} do
        @moduledoc "`LagrangePayments.OrderNumbers` over `#{inspect(n.number)}` (`design/FR-433`)."

        @behaviour LagrangePayments.OrderNumbers

        @max 2_147_483_647
        @tries 5

        @impl true
        def number(key) do
          case current(key) do
            {:ok, row} ->
              {:ok, row.number, {:existing, row.taken_at}}

            :none ->
              case take(key, 0, @tries) do
                {:ok, row, :new} -> {:ok, row.number, :new}
                {:ok, row, :existing} -> {:ok, row.number, {:existing, row.taken_at}}
                error -> error
              end
          end
        end

        @impl true
        def renumber(key) do
          generation =
            case current(key) do
              {:ok, row} -> row.generation + 1
              :none -> 0
            end

          with {:ok, row, _taken} <- take(key, generation, @tries), do: {:ok, row.number}
        end

        defp take(_key, _generation, 0), do: {:error, :order_numbers_exhausted}

        defp take(key, generation, tries) do
          attrs = %{key: key, generation: generation, number: :rand.uniform(@max)}

          case #{domain}.take_order_number(attrs) do
            {:ok, row} ->
              {:ok, row, :new}

            {:error, _taken} ->
              case current(key) do
                {:ok, row} when row.generation >= generation -> {:ok, row, :existing}
                _not_yet -> take(key, generation, tries - 1)
              end
          end
        end

        defp current(key) do
          case #{domain}.current_order_number(key) do
            {:ok, row} -> {:ok, row}
            {:error, _none} -> :none
          end
        end
      end
      """
    end

    defp sweep(n) do
      """
      defmodule #{inspect(n.sweep)} do
        @moduledoc \"\"\"
        Runs `#{inspect(n.payments)}.reconfirm_due/0` every minute
        (`design/FR-434`). `config :#{n.app}, #{inspect(n.sweep)}, enabled: false`
        leaves it to the caller.
        \"\"\"

        use GenServer

        @every :timer.minutes(1)

        def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

        @impl true
        def init(_opts) do
          if Application.get_env(:#{n.app}, __MODULE__, [])[:enabled] == false,
            do: :ignore,
            else: {:ok, schedule(nil)}
        end

        @impl true
        def handle_info(:sweep, state) do
          #{inspect(n.payments)}.reconfirm_due()
          {:noreply, schedule(state)}
        end

        defp schedule(state) do
          Process.send_after(self(), :sweep, @every)
          state
        end
      end
      """
    end

    defp order_refund(n) do
      """
      defmodule #{inspect(n.refund)} do
        @moduledoc \"\"\"
        Money the owner gave back on a paid order. `n` numbers an order's
        refunds from 0, and one `n` is one refund however often its form is
        sent; `:pending` until the provider reports it `:succeeded` or
        `:canceled`.
        \"\"\"

        use Ash.Resource,
          otp_app: :#{n.app},
          domain: #{inspect(n.domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "order_refunds"
          repo #{inspect(n.repo)}
        end

        actions do
          defaults [:read]

          create :request do
            description "Records a refund the owner asked for, before the provider is asked."
            accept [:order_id, :n, :amount_cents, :currency]
          end

          update :record do
            description "Records what the provider says of the refund."
            accept [:provider_ref, :state]
          end

          read :numbered do
            description "Refund `n` of an order."
            get? true
            argument :order_id, :uuid, allow_nil?: false
            argument :n, :integer, allow_nil?: false
            filter expr(order_id == ^arg(:order_id) and n == ^arg(:n))
          end

          read :pending do
            description "Refunds the provider has not settled yet, with their orders."
            filter expr(state == :pending)
            prepare build(load: [:order], sort: [n: :asc])
          end
        end

        attributes do
          uuid_primary_key :id

          attribute :n, :integer do
            allow_nil? false
            public? true
            constraints min: 0
          end

          attribute :amount_cents, :integer do
            allow_nil? false
            public? true
            constraints min: 1
          end

          attribute :currency, :string, allow_nil?: false, public?: true

          attribute :state, :atom do
            allow_nil? false
            public? true
            default :pending
            constraints one_of: [:pending, :succeeded, :canceled]
          end

          attribute :provider_ref, :string, public?: true

          create_timestamp :inserted_at, public?: true
        end

        relationships do
          belongs_to :order, #{inspect(n.order)} do
            allow_nil? false
            attribute_writable? true
          end
        end

        identities do
          identity :unique_number, [:order_id, :n]
        end
      end
      """
    end

    defp payments(n, cart?) do
      domain = inspect(n.domain)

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
              for %{product: product, quantity: quantity} <- #{inspect(n.prefix)}.Cart.lines(cart) do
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
      defmodule #{inspect(n.payments)} do
        @moduledoc \"\"\"
        What the checkout charges and how an order becomes paid. Lines come
        from the visitor's session, which the server signs: the cart when
        there is one, or `:checkout_lines` a page of this application put
        there. Prices are never read from what the browser posts. An order
        is paid only through `LagrangePayments.Notification`, from the payment
        its provider reports.
        \"\"\"

        require Logger

        alias LagrangePayments.Clock
        alias LagrangePayments.Notification
        alias LagrangePayments.Provider

        @first_check 60
        @max_gap 3600
        @window 25 * 3600

        @type line :: %{
                name: String.t(),
                unit_cents: non_neg_integer(),
                quantity: pos_integer(),
                currency: String.t()
              }

        @doc "The providers a checkout in `currency` offers, in order."
        def offered(currency), do: Provider.offered(currency)

        @doc "Whether a checkout in `currency` takes payment: `:not_set_up`, `:test` or `:live`."
        def mode(currency \\\\ "usd"), do: Provider.mode(currency)

        @doc "The lines the visitor's session holds."
        @spec lines(map()) :: [line()]
      #{lines}

        @doc "What `lines` cost together, in the smallest unit of their currency."
        def total_cents(lines), do: lines |> Enum.map(&(&1.unit_cents * &1.quantity)) |> Enum.sum()

        @doc "Whether `lines` are priced in more than one currency, which one payment cannot take."
        def mixed_currency?(lines), do: lines |> Enum.uniq_by(&String.downcase(&1.currency)) |> length() > 1

        @doc \"\"\"
        The pending order for `lines`, all priced in one currency. A checkout
        form `opts[:token]` submitted again finds the order it placed.
        \"\"\"
        def place(lines, opts \\\\ [])
        def place([], _opts), do: {:error, :empty}

        def place([first | _] = lines, opts) do
          if mixed_currency?(lines) do
            {:error, :mixed_currency}
          else
            attrs = %{
              lines: Enum.map(lines, &Map.take(&1, [:name, :unit_cents, :quantity])),
              total_cents: total_cents(lines),
              currency: first.currency,
              email: present(opts[:email]),
              checkout_token: present(opts[:token])
            }

            case placed(attrs) do
              {:ok, order} -> {:ok, order}
              :changed -> create(%{attrs | checkout_token: nil})
              :none -> create(attrs)
            end
          end
        end

        defp placed(%{checkout_token: nil}), do: :none

        defp placed(%{checkout_token: token} = attrs) do
          case #{domain}.get_order_by_checkout(token) do
            {:ok, order} -> if same?(order, attrs), do: {:ok, order}, else: :changed
            {:error, _none} -> :none
          end
        end

        defp same?(order, attrs) do
          order.total_cents == attrs.total_cents and
            String.downcase(order.currency) == String.downcase(attrs.currency) and
            Enum.map(order.lines, &Map.take(&1, [:name, :unit_cents, :quantity])) == attrs.lines
        end

        defp create(attrs) do
          case #{domain}.place_order(attrs) do
            {:ok, order} ->
              {:ok, order}

            {:error, reason} ->
              case placed(attrs) do
                {:ok, order} -> {:ok, order}
                _none -> {:error, reason}
              end
          end
        end

        @doc \"\"\"
        Sends `order` to `provider` for payment: `{:ok, url}` is where the
        visitor pays, and `{:done, order}` means there is nothing left to pay
        there. A submit repeated for the same provider resumes the payment it
        opened; a canceled payment or another provider opens a new attempt.
        \"\"\"
        def pay(%{state: :paid} = order, _provider, _return_url), do: {:done, order}

        def pay(%{total_cents: 0} = order, _provider, _return_url) do
          with {:ok, order} <- #{domain}.mark_order_paid(order, "none", "none"), do: {:done, order}
        end

        def pay(order, provider, return_url) do
          if order.provider == provider.id() and is_binary(order.payment_url),
            do: resume(order, provider, return_url),
            else: start(order, provider, return_url, attempt(order))
        end

        defp resume(order, provider, return_url) do
          case provider.payment(order.provider_ref) do
            {:ok, %{status: :canceled}} ->
              start(order, provider, return_url, order.attempt + 1)

            {:ok, %{status: :succeeded}} ->
              Notification.confirm(provider, order.provider_ref, orders())
              {:done, order}

            _pending_or_unreachable ->
              {:ok, order.payment_url}
          end
        end

        defp attempt(%{provider_ref: nil} = order), do: order.attempt
        defp attempt(order), do: order.attempt + 1

        defp start(order, provider, return_url, attempt) do
          payment = %{
            id: order.id,
            attempt: attempt,
            currency: order.currency,
            total_cents: order.total_cents,
            email: order.email,
            lines: Enum.map(order.lines, &Map.take(&1, [:name, :unit_cents, :quantity]))
          }

          now = Clock.now()

          with {:ok, %{ref: ref, redirect: url}} <-
                 provider.start(payment, return_url, Provider.key(payment)),
               {:ok, _order} <-
                 #{domain}.start_order_payment(order, %{
                   provider: provider.id(),
                   provider_ref: ref,
                   payment_url: url,
                   attempt: attempt,
                   stripe_session_id: if(provider.id() == "stripe", do: ref),
                   payment_started_at: now,
                   next_check_at: DateTime.add(now, @first_check, :second),
                   earlier_refs: earlier_refs(order, now)
                 }) do
            {:ok, url}
          end
        end

        defp earlier_refs(%{provider_ref: nil} = order, now), do: live(order.earlier_refs, now)

        defp earlier_refs(order, now) do
          replaced = %{
            "provider" => order.provider,
            "ref" => order.provider_ref,
            "started_at" => DateTime.to_iso8601(order.payment_started_at || order.inserted_at)
          }

          live([replaced | order.earlier_refs], now)
        end

        defp live(refs, now), do: Enum.filter(refs, &(DateTime.diff(now, started_at(&1)) <= @window))

        defp started_at(%{"started_at" => %DateTime{} = at}), do: at

        defp started_at(%{"started_at" => at}) do
          {:ok, at, _offset} = DateTime.from_iso8601(at)
          at
        end

        @doc \"\"\"
        Asks again about every order whose check is due (`design/FR-434`):
        each payment it started that has not settled, then its pending
        refunds, and schedules its next check. One order's failure is logged
        and never stops the others.
        \"\"\"
        def reconfirm_due(now \\\\ Clock.now()) do
          for order <- #{domain}.list_unsettled_orders!(now) do
            try do
              reconfirm(order, now)
            rescue
              error -> Logger.error("order \#{order.id} could not be checked: \#{Exception.message(error)}")
            end
          end

          :ok
        end

        defp reconfirm(order, now) do
          open = order |> refs() |> live(now) |> Enum.filter(&(asked(order, &1) == :open))
          waiting? = refunds_waiting?(order)

          #{domain}.schedule_order_check(order, %{
            next_check_at: next_check(order, open, waiting?, now),
            earlier_refs: Enum.reject(open, &(&1["ref"] == order.provider_ref))
          })
        end

        defp refs(%{state: :pending, provider_ref: ref} = order) when is_binary(ref) do
          current = %{
            "provider" => order.provider,
            "ref" => ref,
            "started_at" => order.payment_started_at || order.inserted_at
          }

          [current | order.earlier_refs]
        end

        defp refs(order), do: order.earlier_refs

        defp asked(order, %{"provider" => id, "ref" => ref}) do
          with {:ok, provider} <- Provider.fetch(id),
               true <- provider.configured?() do
            case provider.payment(ref) do
              {:ok, %{status: :succeeded}} ->
                case Notification.confirm(provider, ref, orders()) do
                  {:ok, _outcome} -> :done
                  {:error, _unreachable} -> :open
                end

              {:ok, %{status: :canceled}} ->
                :done

              _pending_or_unreachable ->
                :open
            end
          else
            _not_configured ->
              Logger.warning("order \#{order.id}: \#{id} is not configured, so its payment cannot be confirmed")
              :open
          end
        end

        defp refunds_waiting?(order) do
          pending = order.refunds |> Enum.filter(&(&1.state == :pending)) |> Enum.sort_by(& &1.n)

          case {pending, Provider.fetch(order.provider)} do
            {[], _provider} ->
              false

            {pending, {:ok, provider}} ->
              pending
              |> Enum.map(&settle_refund(provider, order, &1))
              |> Enum.any?(&(not match?({:ok, %{state: state}} when state != :pending, &1)))

            {_pending, :error} ->
              true
          end
        end

        defp next_check(order, open, waiting?, now) do
          gap = order.payment_started_at |> Kernel.||(now) |> then(&DateTime.diff(now, &1)) |> max(@first_check) |> min(@max_gap)

          payment =
            case open do
              [] ->
                nil

              open ->
                ends = open |> Enum.map(&DateTime.add(started_at(&1), @window, :second)) |> Enum.max(DateTime)

                if DateTime.compare(now, ends) == :lt,
                  do: Enum.min([DateTime.add(now, gap, :second), ends], DateTime)
              end

          refund = if waiting?, do: DateTime.add(now, gap, :second)

          case Enum.reject([payment, refund], &is_nil/1) do
            [] -> nil
            times -> Enum.min(times, DateTime)
          end
        end

        @doc \"\"\"
        Asks the provider of order `id` whether it is paid: `{:paid | :confirming
        | :unpaid, order}`. `:confirming` is a payment that a provider sending
        no notifications still reports started, which may be paid already.
        \"\"\"
        def confirm_order(id) do
          case get(id) do
            {:ok, order} ->
              order = confirm(order)
              {status(order), order}

            :error ->
              {:unpaid, nil}
          end
        end

        @doc "Asks Stripe whether the order of Checkout Session `session_id` is paid."
        def confirm_session(session_id) do
          case #{domain}.get_order_by_session(session_id) do
            {:ok, order} -> confirm_order(order.id)
            {:error, _not_found} -> {:unpaid, nil}
          end
        end

        defp confirm(%{state: :pending, provider: id, provider_ref: ref} = order)
             when is_binary(ref) do
          with {:ok, provider} <- Provider.fetch(id),
               {:ok, _outcome} <- Notification.confirm(provider, ref, orders()),
               {:ok, order} <- get(order.id) do
            order
          else
            {:error, reason} ->
              Logger.warning("order \#{order.id} could not be confirmed: \#{inspect(reason)}")
              order

            _unknown ->
              order
          end
        end

        defp confirm(order), do: order

        defp status(%{state: :paid}), do: :paid

        defp status(%{provider: id, provider_ref: ref}) when is_binary(ref) do
          with {:ok, provider} <- Provider.fetch(id),
               false <- Provider.notifies?(provider),
               {:ok, %{status: status}} when status in [:pending, :waiting_for_capture] <-
                 provider.payment(ref) do
            :confirming
          else
            _unpaid -> :unpaid
          end
        end

        defp status(_order), do: :unpaid

        @doc \"\"\"
        Refunds `amount` (in the currency's major unit) of paid order `id` as
        its refund number `n`, the count of refunds the owner's form saw. The
        same `n` sent again is the same refund, so the provider is asked
        once; a refund is never more than what is left of the order.
        \"\"\"
        def refund(id, amount, n) do
          with {:ok, id} <- Ecto.UUID.cast(id),
               {:ok, order} <- #{domain}.get_order(id, load: [:refunded_cents, :refund_count]),
               :paid <- order.state,
               {:ok, provider} <- Provider.fetch(order.provider),
               {n, ""} <- Integer.parse(to_string(n)),
               {:ok, refund} <- numbered(order, n, amount) do
            case settle_refund(provider, order, refund) do
              {:error, reason} = error ->
                unless refused?(reason), do: check_soon(order)
                error

              settled ->
                settled
            end
          else
            {:error, reason} -> {:error, reason}
            _invalid -> {:error, :not_refundable}
          end
        end

        defp numbered(order, n, amount) do
          case #{domain}.get_refund(order.id, n) do
            {:ok, refund} ->
              {:ok, refund}

            {:error, _none} when n != order.refund_count ->
              {:error, :stale}

            {:error, _none} ->
              with {:ok, cents} <- refundable(order, amount) do
                attrs = %{order_id: order.id, n: n, amount_cents: cents, currency: order.currency}

                case #{domain}.request_refund(attrs) do
                  {:ok, refund} ->
                    {:ok, refund}

                  {:error, reason} ->
                    case #{domain}.get_refund(order.id, n) do
                      {:ok, refund} -> {:ok, refund}
                      {:error, _none} -> {:error, reason}
                    end
                end
              end
          end
        end

        defp check_soon(order) do
          soon = DateTime.add(Clock.now(), @first_check, :second)

          if is_nil(order.next_check_at) or DateTime.compare(order.next_check_at, soon) == :gt,
            do: #{domain}.schedule_order_check(order, %{next_check_at: soon})
        end

        defp refundable(order, amount) do
          amount = amount |> to_string() |> String.trim() |> String.replace(",", ".")

          case LagrangePayments.Money.from_decimal_string(amount, order.currency) do
            {:ok, cents} when cents > 0 and cents <= order.total_cents - order.refunded_cents ->
              {:ok, cents}

            _beyond ->
              {:error, :amount}
          end
        end

        @doc "Asks the providers about every refund still pending."
        def refresh_refunds do
          for refund <- #{domain}.list_pending_refunds!(),
              {:ok, provider} <- [Provider.fetch(refund.order.provider)] do
            settle_refund(provider, refund.order, refund)
          end

          :ok
        end

        defp settle_refund(_provider, _order, %{state: state} = refund) when state != :pending,
          do: {:ok, refund}

        defp settle_refund(provider, order, %{provider_ref: nil} = refund) do
          {:ok, %{refunds: refunds}} = #{domain}.get_order(order.id, load: [:refunds])
          earlier = Enum.filter(refunds, &(&1.n < refund.n and &1.state != :canceled))

          if Enum.any?(earlier, &is_nil(&1.provider_ref)),
            do: {:error, :earlier_refund_pending},
            else: send_refund(provider, order, refund, Enum.sum(Enum.map(earlier, & &1.amount_cents)))
        end

        defp settle_refund(provider, _order, refund),
          do: settle_refund(provider, nil, refund, refund.provider_ref)

        defp send_refund(provider, order, refund, refunded) do
          money = %{amount: refund.amount_cents, currency: order.currency, refunded: refunded}

          case provider.refund(order.provider_ref, money, Provider.refund_key(order, refund.n)) do
            {:ok, ref} ->
              settle_refund(provider, order, refund, ref)

            {:error, reason} ->
              Logger.warning("refund \#{refund.n} of order \#{order.id} was not made: \#{inspect(reason)}")
              if refused?(reason), do: #{domain}.record_refund(refund, %{state: :canceled})
              {:error, reason}
          end
        end

        defp settle_refund(provider, _order, refund, ref) do
          state =
            case provider.refund_status(ref) do
              {:ok, state} -> state
              {:error, _unreachable} -> :pending
            end

          #{domain}.record_refund(refund, %{provider_ref: ref, state: state})
        end

        defp refused?({_provider, status, _body}) when status in 400..499 and status not in [409, 429], do: true
        defp refused?(:not_paid), do: true
        defp refused?(_unreachable), do: false

        @doc "Handles provider `id`'s notification request: `{http_status, outcome}`."
        def notify(id, conn) do
          case Provider.fetch(id) do
            {:ok, provider} -> Notification.handle(provider, conn, orders())
            :error -> {404, :unknown_provider}
          end
        end

        @doc "This application's orders, as `LagrangePayments.Notification` reads and pays them."
        def orders do
          %{
            find: fn provider, ref ->
              case #{domain}.get_order_by_payment(provider, ref) do
                {:ok, order} -> {:ok, order}
                {:error, _not_found} -> :error
              end
            end,
            get: &get/1,
            mark_paid: fn order, payment ->
              #{domain}.mark_order_paid(order, payment.provider, payment.ref)
            end
          }
        end

        defp get(id) do
          with {:ok, id} <- Ecto.UUID.cast(id),
               {:ok, order} <- #{domain}.get_order(id) do
            {:ok, order}
          else
            _not_found -> :error
          end
        end

        defp present(value) when is_binary(value) do
          case String.trim(value) do
            "" -> nil
            value -> value
          end
        end

        defp present(_none), do: nil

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
        @moduledoc "The checkout's parts: the payment notice, the lines, the pay buttons and an order's status."

        use #{web}, :html

        @symbols %{"usd" => "$", "eur" => "€", "gbp" => "£"}

        @doc ~S'A price in the smallest unit of `currency`, as a shopper reads it: `"$129.50"`.'
        def price(cents, currency) do
          amount = LagrangePayments.Money.to_decimal_string(cents, currency)

          case Map.fetch(@symbols, String.downcase(to_string(currency))) do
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

        @doc \"\"\"
        The form that sends the shopper to a provider's payment page: one
        button per provider. `token` names this form, so submitting it twice
        pays one order. Left out, the providers are those offered for the
        lines' currency and the token is a fresh one.
        \"\"\"
        attr :mode, :atom, required: true
        attr :lines, :list, required: true
        attr :providers, :list, default: nil
        attr :token, :string, default: nil
        attr :email, :boolean, default: nil

        def pay_button(assigns) do
          offered =
            assigns.lines
            |> List.first(%{})
            |> Map.get(:currency, "usd")
            |> LagrangePayments.Provider.offered()

          assigns =
            assigns
            |> assign(:providers, assigns.providers || Enum.map(offered, &%{id: &1.id(), name: &1.name()}))
            |> assign(:token, assigns.token || Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false))
            |> assign(:email, if(is_nil(assigns.email), do: LagrangePayments.Provider.asks_email?(offered), else: assigns.email))

          ~H\"\"\"
          <form :if={@mode != :not_set_up and @lines != []} action="/checkout" method="post" class="pay">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <input type="hidden" name="checkout" value={@token} />
            <label :if={@email} class="receipt-email">
              Email for your receipt <input type="email" name="email" autocomplete="email" />
            </label>
            <button
              :for={provider <- @providers}
              type="submit"
              name="provider"
              value={provider.id}
            >
              {if length(@providers) == 1, do: "Pay", else: "Pay with \#{provider.name}"}
            </button>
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
          <div :if={@status == :confirming} class="order-status confirming" role="status">
            <h2>Your payment is being confirmed. This page updates by itself.</h2>
          </div>
          <div :if={@status not in [:paid, :confirming]} class="order-status unpaid" role="status">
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
          currency = lines |> List.first(%{}) |> Map.get(:currency, "usd")
          offered = Payments.offered(currency)

          {:ok,
           assign(socket,
             lines: lines,
             currency: currency,
             mixed_currency: Payments.mixed_currency?(lines),
             mode: Payments.mode(currency),
             providers: Enum.map(offered, &%{id: &1.id(), name: &1.name()}),
             email: LagrangePayments.Provider.asks_email?(offered),
             token: Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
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
            <#{web}.Checkout.pay_button
              :if={not @mixed_currency}
              mode={@mode}
              lines={@lines}
              providers={@providers}
              token={@token}
              email={@email}
            />
          </main>
          \"\"\"
        end
      end
      """
    end

    defp checkout_controller(web, payments) do
      """
      defmodule #{web}.CheckoutController do
        @moduledoc \"\"\"
        Sends the shopper to the payment page of the provider they chose for
        the lines their session holds. The order is placed `:pending` first,
        so its id names the payment.
        \"\"\"

        use #{web}, :controller

        require Logger

        alias #{inspect(payments)}

        def create(conn, params) do
          with {:ok, order} <-
                 Payments.place(Payments.lines(get_session(conn)),
                   token: params["checkout"],
                   email: params["email"]
                 ),
               {:ok, provider} <- chosen(order, params["provider"]),
               {:ok, url} <- Payments.pay(order, provider, return_url(conn, order)) do
            redirect(conn, external: url)
          else
            {:done, order} ->
              redirect(conn, to: "/order-confirmation?order=" <> order.id)

            {:error, reason} when reason in [:empty, :mixed_currency] ->
              redirect(conn, to: "/checkout")

            {:error, :not_set_up} ->
              conn
              |> put_flash(:error, "Payments are not set up yet. Your order is kept.")
              |> redirect(to: "/checkout")

            {:error, :unavailable} ->
              conn
              |> put_flash(:error, "That way to pay is not available. Please choose another.")
              |> redirect(to: "/checkout")

            {:error, :amount_not_accepted} ->
              conn
              |> put_flash(:error, "This order cannot be paid this way. Please choose another way to pay.")
              |> redirect(to: "/checkout")

            {:error, reason} ->
              Logger.warning("checkout could not open a payment: \#{inspect(reason)}")

              conn
              |> put_flash(:error, "The payment page could not be opened. Please try again.")
              |> redirect(to: "/checkout")
          end
        end

        defp chosen(%{total_cents: 0}, _id), do: {:ok, nil}

        defp chosen(order, id) do
          case {Payments.offered(order.currency), id} do
            {[], _id} ->
              {:error, :not_set_up}

            {[first | _], blank} when blank in [nil, ""] ->
              {:ok, first}

            {offered, id} ->
              case Enum.find(offered, &(&1.id() == id)) do
                nil -> {:error, :unavailable}
                provider -> {:ok, provider}
              end
          end
        end

        defp return_url(conn, order), do: origin(conn) <> "/order-confirmation?order=" <> order.id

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

    defp confirmation_controller(web, payments) do
      """
      defmodule #{web}.OrderConfirmationController do
        @moduledoc "Where a provider returns the shopper: asks the provider whether the order is paid, then says so."

        use #{web}, :controller

        alias #{inspect(payments)}

        def show(conn, %{"order" => id}) when is_binary(id),
          do: answer(conn, Payments.confirm_order(id))

        def show(conn, %{"session_id" => session_id}) when is_binary(session_id),
          do: answer(conn, Payments.confirm_session(session_id))

        def show(conn, _params), do: answer(conn, {:unpaid, nil})

        defp answer(conn, {status, order}) do
          conn =
            if status == :paid,
              do: conn |> delete_session(:cart) |> delete_session(:checkout_lines),
              else: conn

          mode = Payments.mode(if(order, do: order.currency, else: "usd"))
          render(conn, :show, status: status, order: order, mode: mode)
        end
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
            <meta :if={@status == :confirming} http-equiv="refresh" content="10" />
            <h1>Your order</h1>
            <#{web}.Checkout.notice mode={@mode} />
            <#{web}.Checkout.order_status status={@status} order={@order} />
          </main>
          \"\"\"
        end
      end
      """
    end

    defp notification_controller(web, payments) do
      """
      defmodule #{web}.PaymentNotificationController do
        @moduledoc \"\"\"
        A payment provider's notifications. A notification only names a
        payment: the order is paid once the provider, asked again, says that
        payment succeeded for its total. One that does not verify changes
        nothing.
        \"\"\"

        use #{web}, :controller

        alias #{inspect(payments)}

        def create(conn, %{"provider" => provider}) do
          {status, _outcome} = Payments.notify(provider, conn)
          send_resp(conn, status, "")
        end

        def stripe(conn, params), do: create(conn, Map.put(params, "provider", "stripe"))
      end
      """
    end

    defp fake_controller(web, payments) do
      """
      defmodule #{web}.FakePaymentController do
        @moduledoc "The fake provider's payment page: pays or cancels a test payment, then returns."

        use #{web}, :controller

        alias LagrangePayments.Notification
        alias LagrangePayments.Providers.Fake

        def show(conn, %{"ref" => ref}) do
          case Fake.get(ref) do
            {:ok, payment} -> render(conn, :show, payment: payment)
            :error -> send_resp(conn, 404, "")
          end
        end

        def create(conn, %{"ref" => ref} = params) do
          settled = if params["outcome"] == "pay", do: Fake.pay(ref), else: Fake.cancel(ref)

          case settled do
            {:ok, payment} ->
              Notification.confirm(Fake, ref, #{inspect(payments)}.orders())
              redirect(conn, external: payment.return_url)

            :error ->
              send_resp(conn, 404, "")
          end
        end
      end
      """
    end

    defp fake_html(web) do
      """
      defmodule #{web}.FakePaymentHTML do
        use #{web}, :html

        def show(assigns) do
          ~H\"\"\"
          <main class="fake-payment">
            <h1>Test payment</h1>
            <p class="payment-notice test-mode" role="note">Test mode: no real payment is taken.</p>
            <p class="amount">{#{web}.Checkout.price(@payment.amount, @payment.currency)}</p>
            <form :if={@payment.status == :pending} action={"/payments/fake/" <> @payment.ref} method="post">
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <button type="submit" name="outcome" value="pay">Pay</button>
              <button type="submit" name="outcome" value="cancel">Cancel</button>
            </form>
            <p :if={@payment.status != :pending}>This payment is {@payment.status}.</p>
          </main>
          \"\"\"
        end
      end
      """
    end

    defp settings_controller(web) do
      """
      defmodule #{web}.PaymentSettingsController do
        @moduledoc \"\"\"
        The owner's view of payments: which providers take payment, in which
        mode and currencies, which secrets are set (never their values), and
        the exact address each provider sends notifications to.
        \"\"\"

        use #{web}, :controller

        alias LagrangePayments.Provider

        def show(conn, _params) do
          origin = origin(conn)

          providers =
            for provider <- Provider.listed() do
              %{
                id: provider.id(),
                name: provider.name(),
                configured: provider.configured?(),
                mode: provider.configured?() && provider.mode(),
                currencies: currencies(provider),
                secrets: Enum.map(provider.secrets(), &{&1, set?(&1)}),
                notification_url: origin <> "/payments/\#{provider.id()}/webhook"
              }
            end

          render(conn, :show,
            providers: providers,
            vat_code: System.get_env("YOOKASSA_VAT_CODE"),
            fake: LagrangePayments.Providers.Fake.configured?()
          )
        end

        defp currencies(provider) do
          case provider.currencies() do
            :any -> "any"
            list -> Enum.join(list, ", ")
          end
        end

        defp set?(name), do: System.get_env(name) not in [nil, ""]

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

    defp settings_html(web) do
      """
      defmodule #{web}.PaymentSettingsHTML do
        use #{web}, :html

        def show(assigns) do
          ~H\"\"\"
          <main class="payment-settings">
            <h1>Payments</h1>
            <p :if={@fake} class="payment-notice test-mode" role="note">
              While no provider is set up, the checkout takes test payments on this site's own page.
            </p>
            <section :for={provider <- @providers} class="provider" id={"provider-\#{provider.id}"}>
              <h2>{provider.name}</h2>
              <p :if={not provider.configured} class="not-set-up">
                Not set up: the checkout does not offer {provider.name} until its secrets are set.
              </p>
              <p :if={provider.mode == :test} class="test-mode">Test mode: no real payment is taken.</p>
              <p :if={provider.mode == :live} class="live">Taking real payments.</p>
              <p>Currencies: {provider.currencies}</p>
              <ul class="secrets">
                <li :for={{name, set} <- provider.secrets}>
                  <code>{name}</code>: {if set, do: "set", else: "not set"}
                </li>
              </ul>
              <p>
                Notifications go to <code class="notification-url">{provider.notification_url}</code>.
              </p>
              <p :if={provider.id == "yookassa"} class="notification-hint">
                Enter this address under HTTP notifications in your YooKassa account. Until it
                is set there, an order is confirmed only when the buyer returns to this site.
              </p>
              <p :if={provider.id == "stripe"} class="notification-hint">
                Until <code>STRIPE_WEBHOOK_SECRET</code> is set, an order is confirmed only when
                the buyer returns to this site.
              </p>
              <p :if={provider.id == "yookassa"}>
                Receipt VAT code: {@vat_code || "not set, so no receipt is sent"}
              </p>
            </section>
          </main>
          \"\"\"
        end
      end
      """
    end

    defp orders_controller(web, domain, payments) do
      """
      defmodule #{web}.OrdersController do
        use #{web}, :controller

        alias #{inspect(payments)}

        def index(conn, _params) do
          Payments.refresh_refunds()
          orders = #{inspect(domain)}.list_orders!(load: [:refunded_cents, :refund_count])
          render(conn, :index, orders: orders)
        end

        def refund(conn, %{"id" => id} = params) do
          conn =
            case Payments.refund(id, params["amount"], params["n"]) do
              {:ok, _refund} ->
                put_flash(conn, :info, "The refund is on its way.")

              {:error, :amount} ->
                put_flash(conn, :error, "Enter an amount up to what is left to refund.")

              {:error, :stale} ->
                put_flash(conn, :error, "This order was refunded meanwhile. Check it and try again.")

              {:error, :earlier_refund_pending} ->
                put_flash(conn, :info, "This refund is sent once the previous one is.")

              {:error, :awaiting_settlement} ->
                put_flash(conn, :info, "The bank settles the payment first; the refund is sent then.")

              {:error, _reason} ->
                put_flash(conn, :error, "The refund could not be made. Please try again later.")
            end

          redirect(conn, to: "/owner/orders")
        end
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
            <p :if={Phoenix.Flash.get(@flash, :info)} role="status">{Phoenix.Flash.get(@flash, :info)}</p>
            <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">{Phoenix.Flash.get(@flash, :error)}</p>
            <p :if={@orders == []} class="orders-empty">No order yet.</p>
            <table :if={@orders != []} class="orders">
              <thead>
                <tr><th>Placed</th><th>Items</th><th>Total</th><th>Paid with</th><th>State</th><th>Refunds</th></tr>
              </thead>
              <tbody>
                <tr :for={order <- @orders} data-state={order.state}>
                  <td>{Calendar.strftime(order.inserted_at, "%Y-%m-%d %H:%M")}</td>
                  <td>{Enum.map_join(order.lines, ", ", &"\#{&1.name} × \#{&1.quantity}")}</td>
                  <td>{#{web}.Checkout.price(order.total_cents, order.currency)}</td>
                  <td class="provider">{order.provider}</td>
                  <td class="state">{order.state}</td>
                  <td>
                    <span :if={order.refunded_cents > 0} class="refunded">
                      Refunded {#{web}.Checkout.price(order.refunded_cents, order.currency)}
                    </span>
                    <form
                      :if={order.state == :paid and order.refunded_cents < order.total_cents}
                      action={"/owner/orders/\#{order.id}/refund"}
                      method="post"
                      class="refund"
                    >
                      <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                      <input type="hidden" name="n" value={order.refund_count} />
                      <input
                        type="text"
                        name="amount"
                        inputmode="decimal"
                        aria-label="Amount to refund"
                        placeholder={#{web}.Checkout.price(order.total_cents - order.refunded_cents, order.currency)}
                      />
                      <button type="submit">Refund</button>
                    </form>
                  </td>
                </tr>
              </tbody>
            </table>
          </main>
          \"\"\"
        end
      end
      """
    end

    defp test(app, web, repo, payments) do
      """
      defmodule #{web}.CheckoutTest do
        use ExUnit.Case, async: false

        import Phoenix.ConnTest
        import Plug.Conn, only: [put_req_header: 3]
        import LagrangeTestKit.ConnCase, only: [as_owner: 2]

        alias LagrangePayments.Fake

        @endpoint #{web}.Endpoint
        @lines [%{"name" => "Enamel Mug", "unit_cents" => 1800, "quantity" => 2, "currency" => "usd"}]

        setup do
          :ok = Ecto.Adapters.SQL.Sandbox.checkout(#{repo})
          Ecto.Adapters.SQL.Sandbox.mode(#{repo}, {:shared, self()})
          Application.put_env(:lagrange_payments, :secret_key, "sk_test_application")
          on_exit(fn -> Application.delete_env(:lagrange_payments, :secret_key) end)
          :ok
        end

        defp token(lines \\\\ @lines) do
          html = build_conn() |> init_test_session(checkout_lines: lines) |> get("/checkout") |> html_response(200)
          [input] = Regex.run(~r/<input[^>]*name="checkout"[^>]*>/, html)
          [_, token] = Regex.run(~r/value="([^"]+)"/, input)
          token
        end

        defp submit(token, params \\\\ %{}) do
          build_conn()
          |> init_test_session(checkout_lines: @lines)
          |> post("/checkout", Map.merge(%{"checkout" => token}, params))
        end

        defp checkout! do
          assert "https://checkout.stripe.com/" <> _ = token() |> submit() |> redirected_to(302)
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

        defp order_id(session_id) do
          %{rows: [[id]]} =
            #{repo}.query!("select id::text from orders where provider_ref = $1", [session_id])

          id
        end

        defp webhook(body, signature, path \\\\ "/webhooks/stripe") do
          build_conn()
          |> put_req_header("content-type", "application/json")
          |> put_req_header("stripe-signature", signature)
          |> post(path, body)
        end

        test "the checkout says a test key takes no real payment" do
          html =
            build_conn() |> init_test_session(checkout_lines: @lines) |> get("/checkout") |> html_response(200)

          assert html =~ "no real payment is taken"
          assert html =~ "$36.00"
          assert html =~ ~s(name="provider")
        end

        test "without a key the checkout says payments are not set up and keeps the order" do
          Application.delete_env(:lagrange_payments, :secret_key)
          conn = build_conn() |> init_test_session(checkout_lines: @lines) |> post("/checkout")

          assert redirected_to(conn, 302) == "/checkout"
          assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "not set up"
          assert %{rows: [[1]]} = #{repo}.query!("select count(*) from orders")
        end

        test "the order records the provider and the payment it opened" do
          session = checkout!()

          ref = session["id"]

          assert %{rows: [["stripe", ^ref, ^ref]]} =
                   #{repo}.query!("select provider, provider_ref, stripe_session_id from orders")
        end

        test "a checkout form submitted twice opens one payment for one order" do
          token = token()
          first = token |> submit() |> redirected_to(302)
          second = token |> submit() |> redirected_to(302)

          assert first == second
          assert %{rows: [[id]]} = #{repo}.query!("select id::text from orders")
          assert Enum.count(Fake.sessions(), &(&1["client_reference_id"] == id)) == 1
        end

        test "a paid session's return page marks the order paid" do
          session = checkout!()
          Fake.pay(session["id"])

          html =
            build_conn()
            |> get("/order-confirmation?order=" <> order_id(session["id"]))
            |> html_response(200)

          assert html =~ "Your order is paid"
          assert {"paid", %NaiveDateTime{}} = order(session["id"])
        end

        test "an unpaid session's return page leaves the order pending" do
          session = checkout!()

          html =
            build_conn()
            |> get("/order-confirmation?order=" <> order_id(session["id"]))
            |> html_response(200)

          assert html =~ "did not complete"
          assert {"pending", nil} = order(session["id"])
        end

        test "a return page that names the session still confirms the order" do
          session = checkout!()
          Fake.pay(session["id"])

          html = build_conn() |> get("/order-confirmation?session_id=\#{session["id"]}") |> html_response(200)

          assert html =~ "Your order is paid"
          assert {"paid", %NaiveDateTime{}} = order(session["id"])
        end

        test "a signed webhook event pays the order after the shopper left, on either path" do
          for path <- ["/webhooks/stripe", "/payments/stripe/webhook"] do
            session = checkout!()
            Fake.pay(session["id"])
            {body, signature} = Fake.event(session["id"])

            assert webhook(body, signature, path) |> response(200)
            assert {"paid", %NaiveDateTime{}} = order(session["id"])
          end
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
              LagrangePayments.Stripe.create_session(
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

        test "without keys the fake provider's page pays the order, and a canceled one is not paid" do
          Application.delete_env(:lagrange_payments, :secret_key)
          Application.put_env(:lagrange_payments, :fake, true)
          on_exit(fn -> Application.delete_env(:lagrange_payments, :fake) end)

          for {outcome, state, says} <- [{"cancel", "pending", "did not complete"}, {"pay", "paid", "Your order is paid"}] do
            "/payments/fake/" <> ref = token() |> submit() |> redirected_to(302)
            assert build_conn() |> get("/payments/fake/" <> ref) |> html_response(200) =~ "Pay"

            back = build_conn() |> post("/payments/fake/" <> ref, %{"outcome" => outcome}) |> redirected_to(302)
            assert build_conn() |> get(back) |> html_response(200) =~ says

            assert %{rows: [[^state]]} =
                     #{repo}.query!("select state from orders where provider_ref = $1", [ref])
          end
        end

        test "a notification for a provider the application does not have is answered 404" do
          conn =
            build_conn()
            |> put_req_header("content-type", "application/json")
            |> post("/payments/nobody/webhook", "{}")

          assert conn.status == 404
        end

        test "the owner refunds part of a paid order once, and never more than is left" do
          session = checkout!()
          Fake.pay(session["id"])
          id = order_id(session["id"])
          build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
          owner = fn -> as_owner(build_conn(), :#{app}) end

          for _press <- 1..2 do
            assert owner.() |> post("/owner/orders/\#{id}/refund", %{"amount" => "5,00", "n" => "0"}) |> redirected_to(302)
          end

          intent = Fake.session(session["id"])["payment_intent"]
          assert [%{"amount" => 500}] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

          conn = owner.() |> post("/owner/orders/\#{id}/refund", %{"amount" => "31.01", "n" => "1"})
          assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "left to refund"

          assert %{rows: [[500, "succeeded"]]} =
                   #{repo}.query!("select amount_cents, state from order_refunds where order_id::text = $1", [id])

          assert owner.() |> get("/owner/orders") |> html_response(200) =~ ~r/class="refunded"[^>]*>\\s*Refunded \\$5\\.00/
        end

        test "a refund Stripe answers 409 or 429 to stays pending and is counted once made" do
          session = checkout!()
          Fake.pay(session["id"])
          id = order_id(session["id"])
          build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
          owner = fn -> as_owner(build_conn(), :#{app}) end

          for {status, n} <- [{409, 0}, {429, 1}] do
            Fake.answer_next_refund(status)
            assert owner.() |> post("/owner/orders/\#{id}/refund", %{"amount" => "5,00", "n" => "\#{n}"}) |> redirected_to(302)
            assert owner.() |> get("/owner/orders") |> html_response(200)
          end

          intent = Fake.session(session["id"])["payment_intent"]
          assert [%{"amount" => 500}, %{"amount" => 500}] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

          assert %{rows: [["succeeded"], ["succeeded"]]} =
                   #{repo}.query!("select state from order_refunds where order_id::text = $1 order by n", [id])
        end

        defp fake_provider! do
          Application.delete_env(:lagrange_payments, :secret_key)
          Application.put_env(:lagrange_payments, :fake, true)
          on_exit(fn -> Application.delete_env(:lagrange_payments, :fake) end)
          "/payments/fake/" <> ref = token() |> submit() |> redirected_to(302)
          ref
        end

        defp checks(ref) do
          %{rows: [[id, state, paid_at, started_at, next_check_at]]} =
            #{repo}.query!(
              "select id::text, state, paid_at, payment_started_at, next_check_at from orders where provider_ref = $1",
              [ref]
            )

          %{id: id, state: state, paid_at: paid_at, started_at: started_at, next_check_at: next_check_at}
        end

        defp utc(%NaiveDateTime{} = at), do: DateTime.from_naive!(at, "Etc/UTC")

        test "a payment still started reads as being confirmed, and the sweep pays it once" do
          ref = fake_provider!()
          %{id: id} = checks(ref)

          html = build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
          assert html =~ "Your payment is being confirmed. This page updates by itself."
          assert html =~ ~s(http-equiv="refresh")
          refute html =~ "Back to checkout"

          {:ok, _paid} = LagrangePayments.Providers.Fake.pay(ref)
          assert :ok = #{payments}.reconfirm_due(DateTime.add(DateTime.utc_now(), 120, :second))
          assert %{state: "paid", paid_at: %NaiveDateTime{} = paid_at, next_check_at: nil} = checks(ref)

          assert build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200) =~ "Your order is paid"
          assert %{paid_at: ^paid_at} = checks(ref)
        end

        test "an abandoned payment is asked at most hourly and never after 25 hours" do
          ref = fake_provider!()
          %{started_at: started_at, next_check_at: first} = checks(ref)
          started_at = utc(started_at)
          assert DateTime.diff(utc(first), started_at) == 60

          times =
            Stream.unfold(utc(first), fn
              nil ->
                nil

              at ->
                :ok = #{payments}.reconfirm_due(at)
                next = checks(ref).next_check_at
                {at, next && utc(next)}
            end)
            |> Enum.take(100)

          assert length(times) < 100
          assert times == Enum.sort(times, DateTime)
          assert Enum.all?(Enum.zip(times, tl(times)), fn {a, b} -> DateTime.diff(b, a) <= 3600 end)
          assert DateTime.diff(List.last(times), started_at) <= 25 * 3600
          assert DateTime.diff(List.last(times), started_at) > 24 * 3600
          assert %{state: "pending", next_check_at: nil} = checks(ref)
        end

        test "an order number is one per key, and a renumbered key gets one no key held" do
          numbers = #{payments}.OrderNumbers
          {:ok, n, :new} = numbers.number("order-a-1")
          assert {:ok, ^n, {:existing, %DateTime{}}} = numbers.number("order-a-1")
          {:ok, m, :new} = numbers.number("order-b-1")
          assert m != n
          {:ok, r} = numbers.renumber("order-a-1")
          assert r not in [n, m]
          assert {:ok, ^r, {:existing, _taken}} = numbers.number("order-a-1")

          taken =
            1..20
            |> Enum.map(fn _ -> Task.async(fn -> numbers.number("order-c-1") end) end)
            |> Enum.map(&Task.await/1)

          assert [{:ok, c, _}] = Enum.uniq_by(taken, fn {:ok, number, _} -> number end)
          assert c not in [n, m, r]
        end

        test "a refund waits for the one before it to be sent" do
          session = checkout!()
          Fake.pay(session["id"])
          id = order_id(session["id"])
          build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
          owner = fn -> as_owner(build_conn(), :#{app}) end
          intent = Fake.session(session["id"])["payment_intent"]

          Fake.answer_next_refund(409)
          owner.() |> post("/owner/orders/\#{id}/refund", %{"amount" => "5,00", "n" => "0"})
          conn = owner.() |> post("/owner/orders/\#{id}/refund", %{"amount" => "5,00", "n" => "1"})

          assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "once the previous one is"
          assert [%{"amount" => 500}] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

          assert owner.() |> get("/owner/orders") |> html_response(200)
          assert [_first, _second] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

          assert %{rows: [["succeeded"], ["succeeded"]]} =
                   #{repo}.query!("select state from order_refunds where order_id::text = $1 order by n", [id])
        end

        test "the payments page names each provider's secrets and exact notification address" do

          html =
            build_conn()
            |> as_owner(:#{app})
            |> put_req_header("x-forwarded-proto", "https")
            |> put_req_header("x-forwarded-host", "shop.example.com")
            |> get("/owner/payments")
            |> html_response(200)

          assert html =~ "https://shop.example.com/payments/yookassa/webhook"
          assert html =~ "https://shop.example.com/payments/stripe/webhook"
          assert html =~ "YOOKASSA_SECRET_KEY"
          assert html =~ "confirmed only when the buyer returns"
          refute html =~ "sk_test_application"
        end

        test "the owner reads orders, their provider and their state" do
          checkout!()

          html =
            build_conn()
            |> as_owner(:#{app})
            |> get("/owner/orders")
            |> html_response(200)

          assert html =~ "Enamel Mug × 2"
          assert html =~ "pending"
          assert html =~ "stripe"
        end
      end
      """
    end
  end
end
