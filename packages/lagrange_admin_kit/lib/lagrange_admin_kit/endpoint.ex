defmodule LagrangeAdminKit.Endpoint do
  @moduledoc """
  The admin endpoint a product mounts (`admin-console/FR-059`):
  `use LagrangeAdminKit.Endpoint` with every option below, in the module
  `config :lagrange_admin_kit, :endpoint` names. A missing option fails the
  product's compile.

    * `:otp_app` -- the product's app: its endpoint config, its static files
      and the config the kit reads at run time.
    * `:router` -- the product's router, which `use`s `LagrangeAdminWeb.Routes`.
    * `:product_admin` -- the product's `LagrangeAdminWeb.ProductAdmin` declaration.
    * `:studio` and `:gallery` -- `{otp_app, endpoint}` of the customer
      endpoints that serve recorded pictures and template previews.
  """
  @moduledoc tier: :extension

  @callback otp_app() :: atom()
  @callback product_admin() :: module()
  @callback customer_endpoint(:studio | :gallery) :: {atom(), module()}

  @options [:otp_app, :router, :product_admin, :studio, :gallery]

  defmacro __using__(opts) do
    [otp_app, router, product_admin, studio, gallery] =
      Enum.map(@options, &Keyword.fetch!(opts, &1))

    quote do
      use Phoenix.Endpoint, otp_app: unquote(otp_app)

      plug LagrangeWebKit.Serving

      @behaviour LagrangeAdminKit.Endpoint

      @impl LagrangeAdminKit.Endpoint
      def otp_app, do: unquote(otp_app)

      @impl LagrangeAdminKit.Endpoint
      def product_admin, do: unquote(product_admin)

      @impl LagrangeAdminKit.Endpoint
      def customer_endpoint(:studio), do: unquote(studio)
      def customer_endpoint(:gallery), do: unquote(gallery)

      # The cookie settings live in `config/config.exs`.
      @session_options Application.compile_env!(unquote(otp_app), [__MODULE__, :session_options])

      # WebSocket only: the origin check (`config/config.exs`) guards it.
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
