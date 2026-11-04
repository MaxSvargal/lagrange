defmodule LagrangeWeb.Test.ScreenCase do
  @moduledoc "Signs a person in and seeds the units and items the screen tests draw."
  use Boundary, top_level?: true, check: [in: false, out: false]

  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Test.Catalog

  def person do
    {user, _password} = Generators.Accounts.user()
    Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})
  end

  def signed_in(user) do
    Phoenix.ConnTest.build_conn()
    |> Plug.Test.init_test_session(%{})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end

  def unit(title, hidden? \\ false),
    do: Ash.Seed.seed!(Catalog.Unit, %{title: title, hidden: hidden?})

  def item(owner, attrs \\ %{}) do
    Ash.Seed.seed!(Catalog.Item, Map.merge(%{name: "Bolt", owner_id: owner.id}, attrs))
  end

  @doc "Writes a screen module over `resource` into `dir`, compiles it and returns its file."
  def write_screen(dir, module, opts, resource \\ Catalog.Unit) do
    file = Path.join(dir, Macro.underscore(module) |> Path.basename()) <> ".ex"

    File.write!(file, """
    defmodule #{inspect(module)} do
      use LagrangeWeb.Screen, #{opts |> Enum.map_join(", ", fn {k, v} -> "#{k}: #{inspect(v)}" end)}

      backpex do
        resource #{inspect(resource)}
        layout {LagrangeWeb.Test.ScreenLayout, :screen}

        fields do
          field :#{if resource == Catalog.Unit, do: "title", else: "name"}
        end
      end
    end
    """)

    Code.compile_file(file)
    file
  end

  @doc "Compiles a router mounting the screens under `dir` and returns it."
  def compile_router(dir) do
    router = Module.concat(LagrangeWeb.Test, "Router#{System.unique_integer([:positive])}")

    Code.compile_string("""
    defmodule #{inspect(router)} do
      use Phoenix.Router
      use AshAuthentication.Phoenix.Router
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
      import LagrangeWeb.Shell.Router

      shell_pipelines()
      lagrange_screens(paths: [#{inspect(dir)}])
    end
    """)

    router
  end

  @doc "A child spec for an endpoint serving `router`, signed like the screen endpoint."
  def endpoint(router) do
    endpoint = Module.concat(router, Endpoint)

    Code.compile_string("""
    defmodule #{inspect(endpoint)} do
      use Phoenix.Endpoint, otp_app: :lagrange_web_kit
      @session_options [store: :cookie, key: "_screen_test", signing_salt: "screen-test-salt"]
      socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]
      plug Plug.Session, @session_options
      plug #{inspect(router)}
    end
    """)

    {endpoint,
     secret_key_base: String.duplicate("s", 64),
     live_view: [signing_salt: "screen-test-lv"],
     pubsub_server: LagrangeWebKit.PubSub}
  end
end
