defmodule LagrangeAdminWeb.Routes do
  @moduledoc """
  The platform's admin pipelines and routes, for the product's router to
  `use` (`admin-console/FR-059`). A platform route is added here, not in the
  router. `operator_routes/1` puts the product's routes in the same
  `live_session :operator`, so moving between a platform and a product page
  stays a live navigation.
  """
  @moduledoc tier: :extension

  defmacro __using__(_opts) do
    quote do
      use LagrangeAdminWeb, :router

      import AshAuthentication.Phoenix.Router
      import Backpex.Router
      import Phoenix.LiveDashboard.Router
      import LagrangeAdminWeb.Routes, only: [operator_routes: 1]

      pipeline :browser do
        plug :accepts, ["html"]
        plug :fetch_session
        plug :fetch_live_flash
        plug :put_root_layout, html: {LagrangeAdminWeb.Layouts, :root}
        plug :protect_from_forgery
        plug :put_secure_browser_headers
        # The operator from the admin session's own token, never a customer's.
        plug LagrangeAdminWeb.OperatorAuth, :fetch_operator
      end

      pipeline :operator do
        plug LagrangeAdminWeb.OperatorAuth, :require_operator
        plug LagrangeAdminWeb.Plugs.IdleTimeout
      end

      # Signed out: sign-in, enrollment and the strategy routes they post to.
      scope "/", LagrangeAdminWeb do
        pipe_through :browser

        get "/sign-in", SessionController, :new
        delete "/sign-out", AuthController, :sign_out
        # `/auth/operator/password/sign_in`, the sign-in form's action.
        auth_routes(AuthController, Lagrange.Operators.Operator, path: "/auth")

        live_session :enroll, layout: false do
          live "/enroll", EnrollLive, :show
        end
      end
    end
  end

  @doc "The signed-in operator's routes, with the product's `block` among them, aliased under the router's root."
  defmacro operator_routes(do: block) do
    root = __CALLER__.module |> Module.split() |> hd() |> List.wrap() |> Module.concat()

    quote do
      scope "/", LagrangeAdminWeb do
        pipe_through [:browser, :operator]

        post "/session/touch", SessionController, :touch
        post "/session/step-up", SessionController, :step_up
        backpex_routes()

        live_dashboard "/dashboard",
          metrics: Lagrange.Observability.Telemetry,
          on_mount: [
            {LagrangeAdminWeb.OperatorAuth, :require_operator},
            {LagrangeAdminWeb.Plugs.IdleTimeout, :check_idle}
          ]

        live_session :operator,
          on_mount: [
            {LagrangeAdminWeb.OperatorAuth, :require_operator},
            {LagrangeAdminWeb.Plugs.IdleTimeout, :check_idle},
            Backpex.InitAssigns,
            {LagrangeAdminWeb.ScreenGuard, :guard}
          ] do
          live "/", HomeLive, :index
          live "/tenants/:id", TenantLive.Page, :show
          live "/operators/permissions", OperatorLive.Permissions, :index
          live "/passkeys", PasskeysLive, :index
          live "/agents/prompts", PromptLive.Index, :index
          live "/threads/:id", ThreadLive.Page, :show
          live "/runs", RunLive.Index, :index
          live "/runs/:id", RunLive.Page, :show
          live "/runs/:run_id/stages/:id/context", AtlasLive.StageContext, :show
          live "/performance", PerformanceLive, :index
          live "/observability", ObservabilityLive, :index
          live "/agents", AgentMatrixLive, :index
          live "/agents/profiles/:subject", AgentProfileLive, :show
          live "/agents/prompts/:subject", PromptLive, :show
          live "/agents/tiers", ModelTierLive, :index
          live "/agents/images", ImageModelLive, :index
          live "/agents/caps", PlanCapLive, :index
          live "/agents/experiments", ExperimentLive, :index
          live "/agents/experiments/:id", ExperimentLive.Page, :show
          live "/agents/replays", ReplayLive, :index
          live "/agents/replays/:id", ReplayLive.Page, :show
          live "/agents/map", AtlasLive.Map, :index
          live "/agents/map/:subject", AtlasLive.Inspector, :show
          live "/agents/flow", AtlasLive.Flow, :index
          live "/agents/live", AtlasLive.Server, :index

          scope "/", alias: false do
            scope "/", unquote(root) do
              unquote(block)
            end
          end

          for page <- LagrangeAdminWeb.Pages.platform_live_resources() do
            live_resources page.path, page.live_resource, only: page.only
          end
        end
      end
    end
  end
end
