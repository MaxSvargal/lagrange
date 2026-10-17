if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Cart do
    @example "mix axonn_kit.gen.cart"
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
      %Igniter.Mix.Task.Info{group: :axonn_kit, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnKit.app(igniter)
      prefix = AxonnKit.prefix(igniter)
      web_module = AxonnKit.web(igniter)
      web = inspect(web_module)
      domain = AxonnKit.domain(igniter)
      resource = AxonnKit.resource(igniter, Product)
      cart = inspect(Module.concat(prefix, Cart))

      igniter
      |> Igniter.compose_task("axonn_kit.gen.backend", [])
      |> AxonnKit.create_module(resource, resource(app, resource, domain, AxonnKit.repo(igniter)))
      |> Ash.Domain.Igniter.add_resource_reference(domain, resource)
      |> interface(domain, resource, :add_product, "define :add_product, action: :add")
      |> interface(domain, resource, :list_products, "define :list_products, action: :listed")
      |> interface(
        domain,
        resource,
        :get_product,
        "define :get_product, action: :by_slug, args: [:slug]"
      )
      |> interface(
        domain,
        resource,
        :products_by_ids,
        "define :products_by_ids, action: :by_ids, args: [:ids]"
      )
      |> AxonnKit.create_module(Module.concat(prefix, Cart), cart_module(cart, domain))
      |> AxonnKit.create_module(Module.concat(web_module, Cart), component(web))
      |> AxonnKit.create_module(
        Module.concat(web_module, CartController),
        controller(web, domain, cart)
      )
      |> AxonnKit.create_module(Module.concat(web_module, CartLive), live(web, cart))
      |> AxonnKit.browser_routes("CartController, :add", [
        ~s(live "/cart", CartLive),
        ~s(post "/cart", CartController, :add),
        ~s(post "/cart/remove", CartController, :remove)
      ])
      |> AxonnKit.create_module(
        Module.concat(web_module, CartTest),
        test(web, domain, AxonnKit.repo(igniter)),
        :test
      )
      |> AxonnKit.Seeds.put("products", seeds(domain))
    end

    defp seeds(domain) do
      """
      # Sample products for an empty catalog. Change them in the database, or
      # here before the first build.
      if #{inspect(domain)}.list_products!() == [] do
        for product <- [
              %{slug: "sample-mug", name: "Sample mug", price_cents: 1800, position: 1},
              %{slug: "sample-tote", name: "Sample tote bag", price_cents: 2400, position: 2}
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

          create :add do
            accept [:slug, :name, :description, :price_cents, :currency, :image_url, :position]
            upsert? true
            upsert_identity :unique_slug
          end

          read :listed do
            prepare build(sort: [position: :asc, name: :asc])
          end

          read :by_slug do
            get? true
            argument :slug, :string, allow_nil?: false
            filter expr(slug == ^arg(:slug))
          end

          read :by_ids do
            argument :ids, {:array, :uuid}, allow_nil?: false
            filter expr(id in ^arg(:ids))
            prepare build(sort: [position: :asc, name: :asc])
          end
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
            <input type="hidden" name="product" value={@product.slug} />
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

        def add(conn, %{"product" => slug} = params) do
          case #{inspect(domain)}.get_product(slug) do
            {:ok, product} ->
              cart = Cart.add(cart(conn), product.id, Cart.quantity(params["quantity"]))

              conn
              |> put_session(:cart, cart)
              |> put_flash(:info, "\#{product.name} is in your cart.")
              |> redirect(to: "/cart")

            {:error, _not_found} ->
              conn
              |> put_flash(:error, "That product is no longer for sale.")
              |> redirect(to: "/cart")
          end
        end

        def add(conn, _params), do: redirect(conn, to: "/cart")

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
          \"\"\"
        end
      end
      """
    end

    defp test(web, domain, repo) do
      domain = inspect(domain)
      repo = inspect(repo)

      """
      defmodule #{web}.CartTest do
        use ExUnit.Case, async: false

        import Phoenix.ConnTest
        import PhoenixTest

        @endpoint #{web}.Endpoint

        setup do
          owner = Ecto.Adapters.SQL.Sandbox.start_owner!(#{repo}, shared: true)
          on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)

          {:ok, mug} =
            #{domain}.add_product(%{slug: "mug", name: "Enamel Mug", price_cents: 1800})

          {:ok, conn: build_conn(), mug: mug}
        end

        test "a product added to the cart shows with its price, the total and the count",
             %{conn: conn} do
          conn
          |> post("/cart", %{"product" => "mug", "quantity" => "2"})
          |> recycle()
          |> visit("/cart")
          |> assert_has("[role=status]", text: "Enamel Mug is in your cart.")
          |> assert_has(".cart-lines", text: "Enamel Mug")
          |> assert_has(".total", text: "$36.00")
          |> assert_has(".cart-count", text: "2")
        end

        test "the cart is kept across visits and a line can be removed", %{conn: conn} do
          conn =
            conn
            |> post("/cart", %{"product" => "mug", "quantity" => "1"})
            |> recycle()

          conn
          |> visit("/cart")
          |> assert_has(".cart-lines", text: "Enamel Mug")
          |> click_button("Remove")
          |> assert_path("/cart")
          |> assert_has(".cart-empty", text: "Your cart is empty.")
        end

        test "a quantity that is not a whole number from 1 to 99 adds the nearest one",
             %{conn: conn} do
          conn
          |> post("/cart", %{"product" => "mug", "quantity" => "500"})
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
