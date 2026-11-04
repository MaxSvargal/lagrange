defmodule LagrangeWeb.Shell.Router do
  @moduledoc """
  The shell's router facade (`platform/FR-062`): `shell_pipelines/1` defines
  the browser, sign-in and tenant pipelines from the kit's plugs, so a
  product's router names no plug module.

      use AshAuthentication.Phoenix.Router
      import LagrangeWeb.Shell.Router
      shell_pipelines()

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

  @groups [:auth, :organizations, :invitations]
  @library_overrides AshAuthentication.Phoenix.Overrides.Default

  @doc """
  Defines the pipelines. `otp_app:` defaults to `:lagrange_kernel`, the app
  whose `ash_domains` hold `Lagrange.Accounts`.
  """
  defmacro shell_pipelines(opts \\ []) do
    otp_app = Keyword.get(opts, :otp_app, :lagrange_kernel)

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
        plug LagrangeWeb.Auth.MethodGate
        plug LagrangeWeb.Auth.Throttle
      end

      pipeline :passkey_offer do
        plug LagrangeWeb.Plugs.TakePasskeyOffer
      end
    end
  end

  @doc """
  Mounts the platform's routes and each registered extension's `routes/0`
  (`web-shell/FR-411`).

    * `product:` is the declaration to read, `config :lagrange_kernel, product:`
      by default.
    * `layouts:` is the module whose `root/1` wraps these routes and whose
      `auth/1` wraps their auth pages. `/sign-in`, `/register` and `/reset` then
      render as pages of their own, in place of the panel `/?identity=` asks the
      product's home to draw.
    * `auth_overrides:` lists the override modules ahead of the library's,
      in place of `LagrangeWeb.AuthOverrides`.
    * `except:` lists the groups to leave out: `:auth`, `:organizations` and
      `:invitations`. A left-out group's routes answer not found.
  """
  defmacro lagrange_routes(opts \\ []) do
    opts = Keyword.validate!(opts, [:product, :layouts, :auth_overrides, except: []])

    product =
      Macro.expand(opts[:product], __CALLER__) ||
        Lagrange.Config.get_env(:lagrange_kernel, :product)

    extensions = registered(product)

    case opts[:except] -- @groups do
      [] -> :ok
      unknown -> raise ArgumentError, "except: names no route group: #{inspect(unknown)}"
    end

    quote do
      unquote_splicing(
        for module <- Enum.reject([product | extensions], &is_nil/1),
            do: quote(do: require(unquote(module)))
      )

      unquote(platform_routes(opts))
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

  defp platform_routes(opts) do
    layouts = opts[:layouts]
    groups = for group <- @groups -- opts[:except], do: group(group, opts)

    quote do
      unquote(layout_pipeline(layouts))

      scope "/webhooks", LagrangeWeb do
        post "/:source", WebhookController, :receive
      end

      unquote_splicing(groups)
    end
  end

  defp layout_pipeline(nil), do: nil

  defp layout_pipeline(layouts) do
    quote do
      pipeline :lagrange_layouts do
        plug :put_root_layout, html: {unquote(layouts), :root}
      end
    end
  end

  defp group(:auth, opts) do
    live = [
      otp_app: :lagrange_kernel,
      layout: {opts[:layouts] || LagrangeWeb.Layouts, :auth},
      on_mount_prepend: [{LagrangeWeb.Shell.Hooks, :identity}],
      overrides:
        List.wrap(opts[:auth_overrides] || LagrangeWeb.AuthOverrides) ++
          [LagrangeWeb.AuthBrand, @library_overrides]
    ]

    quote do
      scope "/", LagrangeWeb do
        pipe_through unquote(pipes(opts, [:identity_throttle]))

        post "/auth/user/password/reset_request", AuthController, :request_reset
        auth_routes AuthController, Lagrange.Accounts.User, path: "/auth"

        sign_out_route AuthController, "/sign-out", unquote(live)

        unquote(identity_pages(opts[:layouts], live))
        post "/reset", AuthController, :request_reset

        reset_route unquote([{:auth_routes_prefix, "/auth"} | live])

        get "/confirm_new_user/:token", ConfirmationController, :show
      end
    end
  end

  defp group(:organizations, opts) do
    quote do
      scope "/", LagrangeWeb do
        pipe_through unquote(pipes(opts, [:require_member]))

        get "/organizations", OrganizationController, :index
        post "/organizations", OrganizationController, :create
        post "/organizations/:tenant_id", OrganizationController, :bind
        post "/organizations/:tenant_id/join", OrganizationController, :join
      end
    end
  end

  defp group(:invitations, opts) do
    quote do
      scope "/", LagrangeWeb do
        pipe_through unquote(pipes(opts, []))

        get "/invitations/:id", InvitationController, :show
        post "/invitations/:id/accept", InvitationController, :accept
        get "/exports/:token", ExportController, :show
      end
    end
  end

  defp pipes(opts, rest) do
    if opts[:layouts],
      do: [:browser, :lagrange_layouts | rest],
      else: [:browser | rest]
  end

  defp identity_pages(nil, _live) do
    quote do
      get "/sign-in", AuthController, :front_door
      get "/register", AuthController, :front_door
      get "/reset", AuthController, :front_door
    end
  end

  defp identity_pages(_layouts, live) do
    quote do
      sign_in_route unquote(
                      [
                        register_path: "/register",
                        reset_path: "/reset",
                        auth_routes_prefix: "/auth"
                      ] ++ live
                    )
    end
  end
end
