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

  `lagrange_screens/1` mounts every product screen (`LagrangeWeb.Screen`)
  it finds in the project's sources (`web-shell/FR-427`).
  """
  @moduledoc tier: :public

  @groups [:auth, :organizations, :invitations]
  @library_overrides AshAuthentication.Phoenix.Overrides.Default

  @pipelines [
    :browser,
    :browser_session,
    :browser_user,
    :require_member,
    :tenant,
    :identity_throttle,
    :passkey_offer
  ]

  @doc false
  def pipelines, do: @pipelines

  @doc """
  Defines the pipelines, each led by `LagrangeWeb.Plugs.ContentSecurityPolicy`
  (`web-shell/FR-434`).

    * `otp_app:` defaults to `:lagrange_kernel`, the app whose `ash_domains`
      hold `Lagrange.Accounts`.
    * `csp:` is a `{module, function, args}` answering further sources per
      directive on each request, added to the default policy's.
    * `enforce_csp: true` sends the policy as `content-security-policy`;
      by default it is `content-security-policy-report-only`.
  """
  defmacro shell_pipelines(opts \\ []) do
    otp_app = Keyword.get(opts, :otp_app, :lagrange_kernel)
    csp = [csp: Keyword.get(opts, :csp), enforce: Keyword.get(opts, :enforce_csp, false)]

    pipelines =
      for name <- @pipelines do
        quote do
          pipeline unquote(name) do
            plug LagrangeWeb.Plugs.ContentSecurityPolicy, unquote(csp)
            unquote(pipeline_body(name, otp_app))
          end
        end
      end

    quote do
      @lagrange_shell_csp unquote(csp)
      unquote_splicing(pipelines)
    end
  end

  defp pipeline_body(:browser, _otp_app) do
    quote do
      plug :browser_session
      plug :browser_user
    end
  end

  defp pipeline_body(:browser_session, _otp_app) do
    quote do
      plug :accepts, ["html"]
      plug :fetch_session
      plug LagrangeWeb.Plugs.UnchangedSession
      plug :fetch_live_flash
      plug :put_root_layout, html: {LagrangeWeb.Layouts, :root}
      plug :protect_from_forgery
      plug :put_secure_browser_headers
    end
  end

  defp pipeline_body(:browser_user, otp_app) do
    quote do
      plug :load_from_session, otp_app: unquote(otp_app)
      plug LagrangeWeb.Plugs.Locale
      plug LagrangeWeb.Auth.Throttle, :recall
    end
  end

  defp pipeline_body(:require_member, _otp_app),
    do: quote(do: plug(LagrangeWeb.Plugs.RequireUser))

  defp pipeline_body(:tenant, _otp_app) do
    quote do
      plug LagrangeWeb.Plugs.BindOrganization
      plug LagrangeWeb.Plugs.LoadScope
    end
  end

  defp pipeline_body(:identity_throttle, _otp_app) do
    quote do
      plug LagrangeWeb.Auth.MethodGate
      plug LagrangeWeb.Auth.Throttle
    end
  end

  defp pipeline_body(:passkey_offer, _otp_app),
    do: quote(do: plug(LagrangeWeb.Plugs.TakePasskeyOffer))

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

    product = product(opts, __CALLER__)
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

  @doc """
  Mounts each registered extension's `internal_routes/0` in the router
  `LagrangeWeb.InternalEndpoint` serves (`web-shell/FR-432`). `product:` as
  for `lagrange_routes/1`.
  """
  defmacro lagrange_internal_routes(opts \\ []) do
    contributed(:internal_routes, opts, __CALLER__)
  end

  @doc """
  Plugs each registered extension's `endpoint_plugs/0`, in registration
  order, where the product's endpoint calls it, before its router
  (`web-shell/FR-433`). `product:` as for `lagrange_routes/1`.
  """
  defmacro lagrange_endpoint_plugs(opts \\ []) do
    extensions = opts |> Keyword.validate!([:product]) |> product(__CALLER__) |> registered()

    plugs =
      for extension <- extensions,
          {plug, plug_opts} <- Lagrange.Extension.get(extension, :endpoint_plugs) do
        quote do: plug(unquote(plug), unquote(Macro.escape(plug_opts)))
      end

    quote do: (unquote_splicing(plugs))
  end

  defp contributed(callback, opts, caller) do
    product = opts |> Keyword.validate!([:product]) |> product(caller)
    extensions = registered(product)

    quote do
      unquote_splicing(for module <- extensions, do: quote(do: require(unquote(module))))

      unquote_splicing(
        Enum.flat_map(extensions, &List.wrap(Lagrange.Extension.get(&1, callback)))
      )
    end
  end

  defp product(opts, caller) do
    Macro.expand(opts[:product], caller) || Lagrange.Config.get_env(:lagrange_kernel, :product)
  end

  defp registered(nil), do: []

  defp registered(product) do
    Code.ensure_compiled!(product)

    extensions =
      Enum.map(Lagrange.Platform.Application.extensions(product), fn {module, _options} ->
        module
      end)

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
        plug LagrangeWeb.Plugs.ContentSecurityPolicy,
             Module.get_attribute(__MODULE__, :lagrange_shell_csp, [])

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

  @doc """
  Mounts every module under the project's `elixirc_paths` that calls
  `use LagrangeWeb.Screen`, at its `path` (`web-shell/FR-427`), and defines
  `__screens__/0`, the list `LagrangeWeb.Shell.UI.SideNav.screen_nav/1`
  draws. A new screen file recompiles the router. Two screens sharing a
  `key` or holding overlapping paths fail compilation naming both
  (`web-shell/FR-429`). A screen naming `live_view:` routes its path to
  that LiveView (`web-shell/FR-428`).

    * `paths:` the source directories to search instead.
    * `pipe_through:` the pipelines, `[:browser, :require_member]` by default.
    * `on_mount:` the shell's hooks ahead of Backpex's, the `:member` and
      `:locale` stages of `LagrangeWeb.Shell.Hooks` by default.
  """
  defmacro lagrange_screens(opts \\ []) do
    opts =
      Keyword.validate!(opts, [
        :paths,
        pipe_through: [:browser, :require_member],
        on_mount: [{LagrangeWeb.Shell.Hooks, :member}, {LagrangeWeb.Shell.Hooks, :locale}]
      ])

    dirs =
      case opts[:paths] do
        nil -> Mix.Project.config()[:elixirc_paths] || ["lib"]
        paths -> paths |> Code.eval_quoted([], __CALLER__) |> elem(0)
      end
      |> Enum.map(&Path.expand/1)

    files = LagrangeWeb.Shell.Router.Screens.files(dirs)

    screens =
      try do
        LagrangeWeb.Shell.Router.Screens.load(files)
      rescue
        error in ArgumentError ->
          reraise CompileError,
                  [
                    file: __CALLER__.file,
                    line: __CALLER__.line,
                    description: Exception.message(error)
                  ],
                  __STACKTRACE__
      end

    quote do
      @lagrange_screen_dirs unquote(dirs)
      @lagrange_screen_files unquote(files)
      for file <- @lagrange_screen_files, do: @external_resource(file)

      require AshAuthentication.Phoenix.LiveSession
      require Backpex.Router

      scope "/", alias: false, as: false do
        pipe_through unquote(opts[:pipe_through])
        Backpex.Router.backpex_routes()

        AshAuthentication.Phoenix.LiveSession.ash_authentication_live_session :lagrange_screens,
          otp_app: :lagrange_kernel,
          on_mount: unquote(opts[:on_mount]) ++ [Backpex.InitAssigns] do
          (unquote_splicing(Enum.map(screens, &screen_routes/1)))
        end
      end

      @doc false
      def __screens__, do: unquote(Macro.escape(screens))

      @doc false
      def __mix_recompile__?,
        do:
          LagrangeWeb.Shell.Router.Screens.files(@lagrange_screen_dirs) != @lagrange_screen_files
    end
  end

  defp screen_routes(%{live_view: nil} = screen) do
    quote do
      Backpex.Router.live_resources(unquote(screen.path), unquote(screen.module),
        as: unquote(screen.key)
      )
    end
  end

  defp screen_routes(screen) do
    quote do
      live unquote(screen.path), unquote(screen.live_view), :index, as: unquote(screen.key)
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
