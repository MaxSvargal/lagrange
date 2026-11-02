defmodule LagrangeAdminKit.Endpoint do
  @moduledoc """
  The admin endpoint a product mounts (`admin-console/FR-059`):
  `use LagrangeAdminKit.Endpoint` with every option below, in the module
  `config :lagrange_admin_kit, :endpoint` names. A missing option fails the
  product's compile. The mount answers what the platform asks of a served
  endpoint (`admin-console/FR-061`); a product wires none of it.

    * `:otp_app` -- the product's app: its endpoint config, its static files
      and the config the kit reads at run time.
    * `:router` -- the product's router, which `use`s `LagrangeAdminWeb.Routes`.
    * `:product_admin` -- the product's `LagrangeAdminWeb.ProductAdmin` declaration.
    * `:studio` and `:gallery` -- `{otp_app, endpoint}` of the customer
      endpoints that serve recorded pictures and template previews.

  The endpoint's `:session_options` config is optional: `session_options/2`
  fills the key and salts from the app's name and holds the cookie to
  `admin-console/FR-001`. Its `:check_origin` config may narrow the live socket's
  origin check; turning it off fails the compile.
  """
  @moduledoc tier: :extension

  @callback otp_app() :: atom()
  @callback product_admin() :: module()
  @callback customer_endpoint(:studio | :gallery) :: {atom(), module()}

  @options [:otp_app, :router, :product_admin, :studio, :gallery]

  @doc false
  @spec session_options(atom(), keyword()) :: keyword()
  def session_options(otp_app, configured) do
    [
      key: "_#{otp_app}_admin_key",
      signing_salt: "#{otp_app} admin signing",
      encryption_salt: "#{otp_app} admin encryption"
    ]
    |> Keyword.merge(Keyword.delete(configured, :domain))
    |> Keyword.merge(store: :cookie, same_site: "Strict", secure: true, http_only: true)
  end

  @doc false
  @spec refuse_open_socket!(module(), term()) :: :ok
  def refuse_open_socket!(endpoint, false) do
    raise ArgumentError,
          "#{inspect(endpoint)} sets `check_origin: false`; the admin's live socket refuses " <>
            "every origin but its own (admin-console/FR-001)"
  end

  def refuse_open_socket!(_endpoint, _check_origin), do: :ok

  defmacro __using__(opts) do
    [otp_app, router, product_admin, studio, gallery] =
      Enum.map(@options, &Keyword.fetch!(opts, &1))

    quote do
      use Phoenix.Endpoint, otp_app: unquote(otp_app)

      plug LagrangeWebKit.Serving
      plug LagrangeWeb.Plugs.Health

      @behaviour LagrangeAdminKit.Endpoint

      @impl LagrangeAdminKit.Endpoint
      def otp_app, do: unquote(otp_app)

      @impl LagrangeAdminKit.Endpoint
      def product_admin, do: unquote(product_admin)

      @impl LagrangeAdminKit.Endpoint
      def customer_endpoint(:studio), do: unquote(studio)
      def customer_endpoint(:gallery), do: unquote(gallery)

      @session_options LagrangeAdminKit.Endpoint.session_options(
                         unquote(otp_app),
                         Application.compile_env(
                           unquote(otp_app),
                           [__MODULE__, :session_options],
                           []
                         )
                       )

      LagrangeAdminKit.Endpoint.refuse_open_socket!(
        __MODULE__,
        Application.compile_env(unquote(otp_app), [__MODULE__, :check_origin], true)
      )

      # WebSocket only: the origin check guards it.
      socket "/live", Phoenix.LiveView.Socket,
        websocket: [connect_info: [session: @session_options]],
        longpoll: false

      # Gzipped `phx.digest` output when code reloading is off.
      plug Plug.Static,
        at: "/",
        from: unquote(otp_app),
        gzip: not var!(code_reloading?),
        only: LagrangeAdminWeb.static_paths(),
        raise_on_missing_only: var!(code_reloading?)

      if var!(code_reloading?) do
        socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
        plug Phoenix.LiveReloader
        plug Phoenix.CodeReloader
        plug Phoenix.Ecto.CheckRepoStatus, otp_app: unquote(otp_app)
      end

      plug Plug.RequestId
      plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        pass: ["*/*"],
        json_decoder: Phoenix.json_library()

      plug Plug.MethodOverride
      plug Plug.Head
      plug Plug.Session, @session_options
      # Ahead of the router, so a 404 and an error page carry the headers too.
      # The admin cannot be cached or leaked as a referrer.
      plug LagrangeWebKit.SecurityHeaders,
        csp: {LagrangeAdminWeb.ContentSecurityPolicy, :policy, []},
        headers: [
          {"strict-transport-security", "max-age=63072000; includeSubDomains"},
          {"cache-control", "no-store"},
          {"referrer-policy", "no-referrer"},
          {"x-robots-tag", "noindex, nofollow"}
        ]

      plug unquote(router)
    end
  end
end
