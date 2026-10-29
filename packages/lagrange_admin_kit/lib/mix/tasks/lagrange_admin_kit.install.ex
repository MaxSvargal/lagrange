if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeAdminKit.Install do
    use Boundary, classify_to: LagrangeAdminKit
    @example "mix igniter.install lagrange_admin_kit"
    @moduledoc """
    Mounts the operator console in a product (`platform/FR-074`): the
    `<Prefix>AdminWeb` router, product admin declaration and endpoint, each
    when absent, `config :lagrange_admin_kit, endpoint:`, and the endpoint's
    session, PubSub and secret keys the product does not set. A second run
    changes nothing.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs the operator console into a Lagrange product"

    use Igniter.Mix.Task

    alias Igniter.Project.Config

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = Igniter.Project.Application.app_name(igniter)
      prefix = Igniter.Project.Module.module_name_prefix(igniter)

      [router, admin, endpoint, pubsub, customer] =
        Enum.map(
          ~w(AdminWeb.Router AdminWeb.Admin AdminWeb.Endpoint .PubSub Web.Endpoint),
          &Igniter.Project.Module.parse(inspect(prefix) <> &1)
        )

      igniter
      |> create(router, """
      use LagrangeAdminWeb.Routes

      operator_routes do
      end
      """)
      |> create(admin, "use LagrangeAdminWeb.ProductAdmin\n")
      |> create(endpoint, """
      use LagrangeAdminKit.Endpoint,
        otp_app: #{inspect(app)},
        router: #{inspect(router)},
        product_admin: #{inspect(admin)},
        studio: #{inspect({app, customer})},
        gallery: #{inspect({app, customer})}
      """)
      |> Config.configure_new("config.exs", :lagrange_admin_kit, [:endpoint], endpoint)
      |> Config.configure_new("config.exs", app, [endpoint, :pubsub_server], pubsub)
      |> Config.configure_new("config.exs", app, [endpoint, :live_view], signing_salt: salt())
      |> Config.configure_new("config.exs", app, [endpoint, :session_options],
        store: :cookie,
        key: "_#{app}_admin_key",
        signing_salt: salt(),
        encryption_salt: salt(),
        same_site: "Strict",
        secure: true,
        http_only: true
      )
      |> Config.configure_new("dev.exs", app, [endpoint, :secret_key_base], secret())
      |> Config.configure_new("test.exs", app, [endpoint, :secret_key_base], secret())
      |> Config.configure_runtime_env(
        :prod,
        app,
        [endpoint, :secret_key_base],
        {:code, Sourceror.parse_string!(~s|System.fetch_env!("ADMIN_SECRET_KEY_BASE")|)},
        updater: &{:ok, &1}
      )
      |> Igniter.add_notice(
        "Start #{inspect(endpoint)} in the product's supervision tree and give it a `url:`."
      )
    end

    defp create(igniter, module, body) do
      case Igniter.Project.Module.module_exists(igniter, module) do
        {true, igniter} -> igniter
        {false, igniter} -> Igniter.Project.Module.create_module(igniter, module, body)
      end
    end

    defp salt, do: 12 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
    defp secret, do: 48 |> :crypto.strong_rand_bytes() |> Base.encode64()
  end
end
