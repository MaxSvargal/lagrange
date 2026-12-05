if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Cart do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.cart"
    @moduledoc """
    Adds products and a cart: the `Product` resource in `<App>.Content`, a
    cart kept in the visitor's session, the add-to-cart form, `/cart`, their
    tests, and sample products as the `products` part of the seeds.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds products and a cart kept across visits"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = LagrangeGen.app(igniter)
      prefix = LagrangeGen.prefix(igniter)
      web_module = LagrangeGen.web(igniter)
      web = inspect(web_module)
      domain = LagrangeGen.domain(igniter)
      resource = LagrangeGen.resource(igniter, Product)
      cart = inspect(Module.concat(prefix, Cart))
      {decimal?, igniter} = derived_cents(igniter, resource)

      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> LagrangeGen.ensure_resource(
        resource,
        resource(app, resource, domain, LagrangeGen.repo(igniter)),
        parts(decimal?)
      )
      |> Ash.Domain.Igniter.add_resource_reference(domain, resource)
      |> interfaces(domain, resource)
      |> LagrangeGen.create_module(Module.concat(prefix, Cart), cart_module(cart, domain))
      |> LagrangeGen.create_module(Module.concat(web_module, Cart), component(web))
      |> LagrangeGen.create_module(
        Module.concat(web_module, CartController),
        controller(web, domain, cart)
      )
      |> serve(LagrangeGen.base(igniter), web_module, web, cart)
      |> LagrangeGen.create_module(
        Module.concat(web_module, CartTest),
        test(web, resource, decimal?),
        :test
      )
      |> LagrangeGen.Seeds.put("products", seeds(domain, decimal?))
    end

    defp interfaces(igniter, domain, resource) do
      [
        add_product: "define :add_product, action: :add",
        list_products: "define :list_products, action: :listed",
        get_product: "define :get_product, action: :by_slug, args: [:slug]",
        products_by_ids: "define :products_by_ids, action: :by_ids, args: [:ids]"
      ]
      |> Enum.reduce(igniter, fn {name, code}, igniter ->
        interface(igniter, domain, resource, name, code)
      end)
      |> LagrangeGen.Boundaries.ensure(domain)
    end

    defp serve(igniter, :app, web_module, web, cart) do
      igniter
      |> LagrangeGen.create_module(Module.concat(web_module, CartLive), live(web, cart))
      |> routes(~s(live "/cart", CartLive))
    end

    defp serve(igniter, :site, web_module, web, _cart) do
      igniter
      |> LagrangeGen.create_module(Module.concat(web_module, CartHTML), page(web))
      |> routes(~s(get "/cart", CartController, :show))
    end

    defp routes(igniter, show) do
      LagrangeGen.browser_routes(igniter, "CartController, :add", [
        show,
        ~s(post "/cart", CartController, :add),
        ~s(post "/cart/remove", CartController, :remove)
      ])
    end

    defp derived_cents(igniter, resource) do
      with {true, igniter} <- Igniter.Project.Module.module_exists(igniter, resource),
           {igniter, true} <- Ash.Resource.Igniter.defines_attribute(igniter, resource, :price),
           {igniter, false} <-
             Ash.Resource.Igniter.defines_attribute(igniter, resource, :price_cents) do
        {true, igniter}
      else
        {igniter, _defined} when is_struct(igniter, Igniter) -> {false, igniter}
        {_exists, igniter} -> {false, igniter}
      end
    end

    defp parts(decimal?) do
      cents =
        if decimal?,
          do: [
            {:calculation, :price_cents,
             """
             calculate :price_cents, :integer, expr(fragment("round(coalesce(?, 0) * 100)::integer", price)) do
               public? true
             end
             """},
            {:preparation, :price_cents, "prepare build(load: [:price_cents])"}
          ],
          else: [
            {:attribute, :price_cents,
             "attribute :price_cents, :integer, allow_nil?: false, public?: true, default: 0, constraints: [min: 0]"}
          ]

      [
        {:attribute, :slug,
         "attribute :slug, :string, public?: true, constraints: [max_length: 200]"},
        {:attribute, :name,
         "attribute :name, :string, public?: true, constraints: [max_length: 200]"},
        {:attribute, :description,
         "attribute :description, :string, public?: true, constraints: [max_length: 2000]"},
        {:attribute, :currency,
         ~s(attribute :currency, :string, allow_nil?: false, public?: true, default: "usd", constraints: [max_length: 3, min_length: 3])},
        {:attribute, :image_url,
         "attribute :image_url, :string, public?: true, constraints: [max_length: 2000]"},
        {:attribute, :position,
         "attribute :position, :integer, allow_nil?: false, public?: true, default: 0"},
        {:identity, :unique_slug, "identity :unique_slug, [:slug]"}
      ] ++ cents ++ for({name, code} <- actions(decimal?), do: {:action, name, code})
    end

    defp actions(decimal?) do
      price = if decimal?, do: :price, else: :price_cents

      [
        add: """
        create :add do
          accept [:slug, :name, :description, :#{price}, :currency, :image_url, :position]
          upsert? true
          upsert_identity :unique_slug
        end
        """,
        listed: """
        read :listed do
          prepare build(sort: [position: :asc, name: :asc])
        end
        """,
        by_slug: """
        read :by_slug do
          get? true
          argument :slug, :string, allow_nil?: false
          filter expr(slug == ^arg(:slug))
        end
        """,
        by_ids: """
        read :by_ids do
          argument :ids, {:array, :uuid}, allow_nil?: false
          filter expr(id in ^arg(:ids))
          prepare build(sort: [position: :asc, name: :asc])
        end
        """
      ]
    end

    defp price(true, cents), do: ~s|price: Decimal.new("#{div(cents, 100)}.00")|
    defp price(false, cents), do: "price_cents: #{cents}"

    defp seeds(domain, decimal?) do
      """
      # Sample products for an empty catalog. Change them in the database, or
      # here before the first build.
      if #{inspect(domain)}.list_products!() == [] do
        for product <- [
              %{slug: "sample-mug", name: "Sample mug", #{price(decimal?, 1800)}, position: 1},
              %{slug: "sample-tote", name: "Sample tote bag", #{price(decimal?, 2400)}, position: 2}
            ] do
          #{inspect(domain)}.add_product!(product)
        end
      end
      """
    end

    defp interface(igniter, domain, resource, name, definition),
      do: Ash.Domain.Igniter.add_new_code_interface(igniter, domain, resource, name, definition)

    defp resource(app, resource, domain, repo) do
      """
      defmodule #{inspect(resource)} do
        @moduledoc \"\"\"
        One thing the shop sells. The price is in the smallest unit of `currency`,
        so `12950` in `"usd"` is $129.50.
        \"\"\"

        use Ash.Resource,
          otp_app: :#{app},
          domain: #{inspect(domain)},
          data_layer: AshPostgres.DataLayer

        postgres do
          table "products"
          repo #{inspect(repo)}
        end

        actions do
          defaults [:read]

      #{actions(false) |> Keyword.values() |> Enum.join("\n")}
        end

        attributes do
          uuid_primary_key :id

          attribute :slug, :string do
            allow_nil? false
            public? true
            constraints max_length: 200
          end

          attribute :name, :string do
            allow_nil? false
            public? true
            constraints max_length: 200
          end

          attribute :description, :string do
            public? true
            constraints max_length: 2000
          end

          attribute :price_cents, :integer do
            allow_nil? false
            public? true
            constraints min: 0
          end

          attribute :currency, :string do
            allow_nil? false
            public? true
            default "usd"
            constraints max_length: 3, min_length: 3
          end

          attribute :image_url, :string do
            public? true
            constraints max_length: 2000
          end

          attribute :position, :integer do
            allow_nil? false
            public? true
            default 0
          end
        end

        identities do
          identity :unique_slug, [:slug]
        end
      end
      """
    end

    defp cart_module(cart, domain) do
      """
      defmodule #{cart} do
        @moduledoc \"\"\"
        A cart: product id to quantity, kept in the visitor's session. Prices
        are read from the products as they are now, not as they were when added.
        \"\"\"

        @most 99

        @type t :: %{optional(String.t()) => pos_integer()}

        @doc "The cart's lines, in catalog order. A product removed since drops out."
        def lines(cart) when map_size(cart) == 0, do: []

        def lines(cart) do
          cart
          |> Map.keys()
          |> #{domain}.products_by_ids!()
          |> Enum.map(&%{product: &1, quantity: Map.fetch!(cart, &1.id)})
        end

        @doc "What the lines cost together, in the smallest unit of their currency."
        def total_cents(lines),
          do: lines |> Enum.map(&(&1.product.price_cents * &1.quantity)) |> Enum.sum()

        @doc "How many items the cart holds."
        def count(cart), do: cart |> Map.values() |> Enum.sum()

        @doc "Adds `quantity` of `product_id`, never past #{99} of one product."
        def add(cart, product_id, quantity),
          do: Map.update(cart, product_id, quantity, &min(&1 + quantity, @most))

        @doc "Reads a typed quantity as the nearest whole number from 1 to #{99}."
        def quantity(value) when is_binary(value) do
          case Integer.parse(String.trim(value)) do
            {n, _rest} -> n |> max(1) |> min(@most)
            :error -> 1
          end
        end

        def quantity(_absent), do: 1
      end
      """
    end

    defp component(web) do
      """
      defmodule #{web}.Cart do
        @moduledoc "The cart's parts: the add-to-cart form, its lines and its count."

        use #{web}, :html

        @symbols %{"usd" => "$", "eur" => "€", "gbp" => "£"}

        @doc ~S'A price in the smallest unit of `currency`, as a shopper reads it: `"$129.50"`.'
        def price(cents, currency) do
          amount =
            "\#{div(cents, 100)}.\#{cents |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")}"

          case Map.fetch(@symbols, currency) do
            {:ok, symbol} -> symbol <> amount
            :error -> String.upcase(currency) <> " " <> amount
          end
        end

        @doc "The number of items in the cart."
        attr :count, :integer, default: 0

        def cart_count(assigns) do
          ~H\"\"\"
          <span class="cart-count" aria-label={"\#{@count} items in the cart"}>{@count}</span>
          \"\"\"
        end

        @doc "The form that puts `product` in the cart. It posts to `/cart`."
        attr :product, :map, required: true

        def add_to_cart(assigns) do
          ~H\"\"\"
          <form action="/cart" method="post" class="add-to-cart">
            <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
            <input type="hidden" name="product" value={@product.id} />
            <label>
              Quantity <input type="number" name="quantity" value="1" min="1" max="99" />
            </label>
            <button type="submit">Add to cart</button>
          </form>
          \"\"\"
        end

        @doc "The cart's lines and total; with `removable`, a remove button per line."
        attr :lines, :list, required: true
        attr :total_cents, :integer, required: true
        attr :removable, :boolean, default: false

        def cart_lines(assigns) do
          ~H\"\"\"
          <div :if={@lines == []} class="cart-empty">
            <p>Your cart is empty.</p>
          </div>
          <div :if={@lines != []} class="cart-lines">
            <ul>
              <li :for={line <- @lines}>
                <span class="name">{line.product.name}</span>
                <span class="quantity">× {line.quantity}</span>
                <span class="price">
                  {price(line.product.price_cents * line.quantity, line.product.currency)}
                </span>
                <form :if={@removable} action="/cart/remove" method="post">
                  <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                  <input type="hidden" name="product_id" value={line.product.id} />
                  <button type="submit">Remove</button>
                </form>
              </li>
            </ul>
            <p class="total">
              Total <strong>{price(@total_cents, hd(@lines).product.currency)}</strong>
            </p>
          </div>
          \"\"\"
        end
      end
      """
    end

    defp controller(web, domain, cart) do
      """
      defmodule #{web}.CartController do
        @moduledoc "Changes the cart kept in the visitor's signed session cookie."

        use #{web}, :controller

        alias #{cart}

        def add(conn, %{"product" => id} = params) do
          case #{inspect(domain)}.products_by_ids([id]) do
            {:ok, [product]} ->
              cart = Cart.add(cart(conn), product.id, Cart.quantity(params["quantity"]))

              conn
              |> put_session(:cart, cart)
              |> put_flash(:info, "\#{product.name} is in your cart.")
              |> redirect(to: "/cart")

            _not_for_sale ->
              conn
              |> put_flash(:error, "That product is no longer for sale.")
              |> redirect(to: "/cart")
          end
        end

        def add(conn, _params), do: redirect(conn, to: "/cart")

        def show(conn, _params) do
          lines = Cart.lines(cart(conn))

          render(conn, :show,
            lines: lines,
            total_cents: Cart.total_cents(lines),
            cart_count: Cart.count(cart(conn))
          )
        end

        def remove(conn, %{"product_id" => id}) do
          conn
          |> put_session(:cart, Map.delete(cart(conn), id))
          |> redirect(to: "/cart")
        end

        def remove(conn, _params), do: redirect(conn, to: "/cart")

        defp cart(conn), do: get_session(conn, :cart) || %{}
      end
      """
    end

    defp page(web) do
      """
      defmodule #{web}.CartHTML do
        use #{web}, :html

        def show(assigns) do
          ~H\"\"\"
          #{markup(web)}
          \"\"\"
        end
      end
      """
    end

    defp markup(web) do
      """
      <main class="cart">
        <p :if={Phoenix.Flash.get(@flash, :info)} role="status">
          {Phoenix.Flash.get(@flash, :info)}
        </p>
        <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">
          {Phoenix.Flash.get(@flash, :error)}
        </p>
        <h1>Your cart <#{web}.Cart.cart_count count={@cart_count} /></h1>
        <#{web}.Cart.cart_lines lines={@lines} total_cents={@total_cents} removable />
      </main>
      """
      |> String.trim_trailing()
      |> String.replace("\n", "\n    ")
    end

    defp live(web, cart) do
      """
      defmodule #{web}.CartLive do
        use #{web}, :live_view

        alias #{cart}

        @impl true
        def mount(_params, session, socket) do
          cart = session["cart"] || %{}
          lines = Cart.lines(cart)

          {:ok,
           assign(socket,
             lines: lines,
             total_cents: Cart.total_cents(lines),
             cart_count: Cart.count(cart)
           )}
        end

        @impl true
        def render(assigns) do
          ~H\"\"\"
          #{markup(web)}
          \"\"\"
        end
      end
      """
    end

    defp test(web, resource, decimal?) do
      """
      defmodule #{web}.CartTest do
        use #{web}.ConnCase, async: true

        import PhoenixTest

        setup do
          %{mug: seed!(#{inspect(resource)}, %{slug: "mug", name: "Enamel Mug", #{price(decimal?, 1800)}})}
        end

        test "a product added to the cart shows with its price, the total and the count",
             %{conn: conn, mug: mug} do
          conn
          |> post("/cart", %{"product" => mug.id, "quantity" => "2"})
          |> recycle()
          |> visit("/cart")
          |> assert_has("[role=status]", text: "Enamel Mug is in your cart.")
          |> assert_has(".cart-lines", text: "Enamel Mug")
          |> assert_has(".total", text: "$36.00")
          |> assert_has(".cart-count", text: "2")
        end

        test "the cart is kept across visits and a line can be removed", %{conn: conn, mug: mug} do
          conn =
            conn
            |> post("/cart", %{"product" => mug.id, "quantity" => "1"})
            |> recycle()

          conn
          |> visit("/cart")
          |> assert_has(".cart-lines", text: "Enamel Mug")
          |> click_button("Remove")
          |> assert_path("/cart")
          |> assert_has(".cart-empty", text: "Your cart is empty.")
        end

        test "a quantity that is not a whole number from 1 to 99 adds the nearest one",
             %{conn: conn, mug: mug} do
          conn
          |> post("/cart", %{"product" => mug.id, "quantity" => "500"})
          |> recycle()
          |> visit("/cart")
          |> assert_has(".cart-count", text: "99")
        end

        test "a product no longer for sale is not added, and the visitor is told", %{conn: conn} do
          conn
          |> post("/cart", %{"product" => "gone"})
          |> recycle()
          |> visit("/cart")
          |> assert_has("[role=alert]", text: "no longer for sale")
          |> assert_has(".cart-empty")
        end
      end
      """
    end
  end
end
