defmodule LagrangeWeb.RouterOptionsTest do
  @moduledoc "What a product chooses about the platform's routes (`web-shell/FR-411`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Golden
  alias LagrangeWeb.Auth.Door

  defp table(router) do
    router.__routes__()
    |> Enum.map(fn route ->
      Enum.join(
        [
          route.verb,
          route.path,
          inspect(route.plug),
          inspect(route.plug_opts),
          inspect(route.metadata[:phoenix_live_view]),
          inspect(pipes(router, route))
        ],
        " "
      )
    end)
    |> Enum.sort()
    |> Enum.join("\n")
  end

  defp paths(router) do
    router.__routes__() |> Enum.map(&{&1.verb, &1.path}) |> Enum.sort()
  end

  defp pipes(router, %{verb: verb, path: path}) do
    verb = if verb == :*, do: "GET", else: verb |> to_string() |> String.upcase()
    Phoenix.Router.route_info(router, verb, path, "localhost").pipe_through
  end

  @tag scenario: "web-shell/FR-411/S3"

  @tag subject: "web-shell/FR-411/S3/a-call-with-only-the-product-mounts-the"
  test "a call with only the product mounts the recorded route table" do
    Golden.check(
      "default_routes",
      %{"routes" => table(LagrangeWeb.Test.Router) <> "\n"},
      Path.expand("../golden", __DIR__)
    )
  end

  @tag scenario: "web-shell/FR-411/S3"

  @tag subject: "web-shell/FR-411/S3/a-router-without-a-sign-in-page-keeps"
  test "a router without a sign-in page keeps the front door's panel" do
    routed =
      Plug.Conn.put_private(Plug.Test.conn(:get, "/"), :phoenix_router, LagrangeWeb.Test.Router)

    assert Door.path(routed, "sign-in") == "/?identity=sign-in"
    assert Door.path(Plug.Test.conn(:get, "/"), "reset") == "/?identity=reset"
  end

  @tag scenario: "web-shell/FR-411/S2"

  @tag subject: "web-shell/FR-411/S2/a-group-left-out-answers-not-found-and"
  test "a group left out answers not found, and the rest still answer" do
    router = LagrangeWeb.Test.GroupRouter

    assert_raise Phoenix.Router.NoRouteError, fn ->
      router.call(Plug.Test.conn(:get, "/organizations"), router.init([]))
    end

    for {method, path} <- [
          {"GET", "/sign-in"},
          {"GET", "/invitations/i"},
          {"POST", "/webhooks/telegram"},
          {"GET", "/fixture"}
        ] do
      assert %{plug: _plug} = Phoenix.Router.route_info(router, method, path, "localhost")
    end

    assert paths(LagrangeWeb.Test.Router) -- paths(router) == [
             {:get, "/organizations"},
             {:post, "/organizations"},
             {:post, "/organizations/:tenant_id"},
             {:post, "/organizations/:tenant_id/join"}
           ]
  end

  @tag scenario: "web-shell/FR-411/S2"

  @tag subject: "web-shell/FR-411/S2/a-group-the-platform-does-not-have-is"
  test "a group the platform does not have is refused at compile time" do
    assert_raise ArgumentError, ~r/names no route group: \[:billing\]/, fn ->
      Code.compile_string("""
      defmodule LagrangeWeb.Test.UnknownGroupRouter do
        use Phoenix.Router
        use AshAuthentication.Phoenix.Router
        import Plug.Conn
        import Phoenix.Controller
        import Phoenix.LiveView.Router
        import LagrangeWeb.Shell.Router

        shell_pipelines()
        lagrange_routes(except: [:billing])
      end
      """)
    end
  end
end
