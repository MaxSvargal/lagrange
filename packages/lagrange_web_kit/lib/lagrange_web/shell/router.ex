defmodule LagrangeWeb.Shell.Router do
  @moduledoc """
  The shell's router facade (`platform/FR-062`): `shell_pipelines/1` defines
  the browser, sign-in and tenant pipelines from the kit's plugs, so a
  product's router names no plug module.

      use AshAuthentication.Phoenix.Router
      import LagrangeWeb.Shell.Router
      shell_pipelines otp_app: :lagrange_kernel

  Pipelines: `:browser` (`:browser_session` then `:browser_user`, split for a
  product plug between them), `:require_member` (a signed-in person),
  `:tenant` (the person's bound organization and its scope),
  `:identity_throttle` (in front of the sign-in strategy routes) and
  `:passkey_offer`. `:load_from_session` comes from
  `AshAuthentication.Phoenix.Router`.

  `lagrange_routes/1`, after `shell_pipelines/1`, mounts the platform's
  routes (inbound webhooks, sign-in, organizations, invitations) and each
  extension the product registers, at the paths its `routes/0` declares
  (`web-shell/FR-410`).
  """

  defmacro shell_pipelines(opts) do
    otp_app = Keyword.fetch!(opts, :otp_app)

    quote do
      pipeline :browser do
        plug :browser_session
        plug :browser_user
      end

      pipeline :browser_session do
        plug :accepts, ["html"]
        plug :fetch_session
        plug LagrangeWeb.Plugs.UnchangedSession
        plug :fetch_live_flash
        plug :put_root_layout, html: {LagrangeWeb.Layouts, :root}
        plug :protect_from_forgery
        plug :put_secure_browser_headers
      end

      pipeline :browser_user do
        plug :load_from_session, otp_app: unquote(otp_app)
        plug LagrangeWeb.Plugs.Locale
        plug LagrangeWeb.Auth.Throttle, :recall
      end

      pipeline :require_member do
        plug LagrangeWeb.Plugs.RequireUser
      end

      pipeline :tenant do
        plug LagrangeWeb.Plugs.BindOrganization
        plug LagrangeWeb.Plugs.LoadScope
      end

      pipeline :identity_throttle do
        plug LagrangeWeb.Auth.Throttle
      end

      pipeline :passkey_offer do
        plug LagrangeWeb.Plugs.TakePasskeyOffer
      end
    end
  end

  @doc """
  Mounts the platform's routes and each registered extension's `routes/0`.
  `product:` is the declaration to read, `config :lagrange_kernel, product:`
  by default.
  """
  defmacro lagrange_routes(opts \\ []) do
    product =
      Macro.expand(opts[:product], __CALLER__) ||
        Lagrange.Config.get_env(:lagrange_kernel, :product)

    extensions = registered(product)

    quote do
      unquote_splicing(
        for module <- Enum.reject([product | extensions], &is_nil/1),
            do: quote(do: require(unquote(module)))
      )

      unquote(platform_routes())
      unquote_splicing(Enum.flat_map(extensions, &List.wrap(Lagrange.Extension.get(&1, :routes))))
    end
  end

  defp registered(nil), do: []

  defp registered(product) do
    Code.ensure_compiled!(product)
    extensions = Enum.map(Lagrange.Product.Info.extensions(product) || [], & &1.module)
    Enum.each(extensions, &Code.ensure_compiled!/1)
    extensions
  end

  defp platform_routes do
    quote do
      scope "/webhooks", LagrangeWeb do
        post "/:source", WebhookController, :receive
      end

      scope "/", LagrangeWeb do
        pipe_through [:browser, :identity_throttle]

        post "/auth/user/password/reset_request", AuthController, :request_reset
        auth_routes AuthController, Lagrange.Accounts.User, path: "/auth"

        sign_out_route AuthController, "/sign-out",
          otp_app: :lagrange_kernel,
          layout: {LagrangeWeb.Layouts, :auth},
          on_mount_prepend: [{LagrangeWeb.Shell.Hooks, :identity}],
          overrides: [LagrangeWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]

        get "/sign-in", AuthController, :front_door
        get "/register", AuthController, :front_door
        get "/reset", AuthController, :front_door
        post "/reset", AuthController, :request_reset

        reset_route auth_routes_prefix: "/auth",
                    otp_app: :lagrange_kernel,
                    layout: {LagrangeWeb.Layouts, :auth},
                    on_mount_prepend: [{LagrangeWeb.Shell.Hooks, :identity}],
                    overrides: [
                      LagrangeWeb.AuthOverrides,
                      AshAuthentication.Phoenix.Overrides.Default
                    ]

        get "/confirm_new_user/:token", ConfirmationController, :show
      end

      scope "/", LagrangeWeb do
        pipe_through [:browser, :require_member]

        get "/organizations", OrganizationController, :index
        post "/organizations", OrganizationController, :create
        post "/organizations/:tenant_id", OrganizationController, :bind
        post "/organizations/:tenant_id/join", OrganizationController, :join
      end

      scope "/", LagrangeWeb do
        pipe_through :browser

        get "/invitations/:id", InvitationController, :show
        post "/invitations/:id/accept", InvitationController, :accept
        get "/exports/:token", ExportController, :show
      end
    end
  end
end
