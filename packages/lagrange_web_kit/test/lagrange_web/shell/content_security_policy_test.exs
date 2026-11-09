defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.Router do
  @moduledoc "A product router with the shell's pipelines, routes and screens and no `csp:`."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct)
  lagrange_screens(paths: ["test/support/screens"])
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.Extra do
  @moduledoc "The sources a product adds through `shell_pipelines(csp:)`."
  def extra, do: [{"frame-src", ["https://frames.example"]}, {"script-src", ["'sha256-X'"]}]
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.ExtendedRouter do
  @moduledoc "A product router naming `csp:` and its own layouts."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines(csp: {LagrangeWeb.Shell.ContentSecurityPolicyTest.Extra, :extra, []})
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct, layouts: LagrangeWeb.Layouts)
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.EnforcedRouter do
  @moduledoc "A product router that enforces the default policy."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines(enforce_csp: true)
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct, layouts: LagrangeWeb.Layouts)
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.Endpoint do
  @moduledoc "An endpoint setting its own policy ahead of the router, as the admin console does."
  use Boundary, top_level?: true, check: [in: false, out: false]
  use Phoenix.Endpoint, otp_app: :lagrange_web_kit

  plug(Plug.Session, store: :cookie, key: "_csp_test", signing_salt: "csp-test-salt")
  plug(LagrangeWebKit.SecurityHeaders, csp: {__MODULE__, :policy, []})
  plug(LagrangeWeb.Shell.ContentSecurityPolicyTest.Router)

  def policy, do: "default-src 'none'; frame-ancestors 'none'"
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest.StaticEndpoint do
  @moduledoc "An endpoint whose static files come from an origin of their own."
  def url, do: "https://app.example"
  def static_url, do: "https://static.example"
  def config(:secret_key_base), do: String.duplicate("c", 64)
  def config(_key, default), do: default
end

defmodule LagrangeWeb.Shell.ContentSecurityPolicyTest do
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.ContentSecurityPolicyTest.{
    Endpoint,
    EnforcedRouter,
    ExtendedRouter,
    Router
  }

  @kit_endpoint LagrangeWebKit.TestEndpoint
  @report_only "content-security-policy-report-only"
  @enforced "content-security-policy"
  @phoenix_default "base-uri 'self'; frame-ancestors 'self';"

  # Every inline script the root layout renders with a client scope, as the
  # browser reads it.
  defp inline_scripts do
    (&LagrangeWeb.Layouts.root/1)
    |> render_component(
      inner_content: Phoenix.HTML.raw("<main></main>"),
      client_scope: %{user: "u", project: "p"}
    )
    |> LazyHTML.from_document()
    |> LazyHTML.query("script:not([src])")
    |> Enum.map(&LazyHTML.text/1)
  end

  defp sha256(text), do: "'sha256-#{Base.encode64(:crypto.hash(:sha256, text))}'"

  # Design D2, for an endpoint at http://localhost with no static_url and no
  # code reloader.
  defp default_policy do
    hashes = inline_scripts() |> Enum.map(&sha256/1) |> Enum.uniq()

    Enum.join(
      [
        "default-src 'self'",
        Enum.join(["script-src 'self'" | hashes], " "),
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data:",
        "font-src 'self'",
        "connect-src 'self' ws://localhost",
        "frame-src 'none'",
        "object-src 'none'",
        "base-uri 'self'",
        "frame-ancestors 'self'",
        "form-action 'self'"
      ],
      "; "
    )
  end

  defp directives(policy) do
    for directive <- String.split(policy, ";", trim: true) do
      [name | sources] = String.split(directive)
      {name, sources}
    end
  end

  defp conn(method \\ :get, path \\ "/", endpoint \\ @kit_endpoint) do
    build_conn(method, path)
    |> init_test_session(%{})
    |> Plug.Conn.put_private(:phoenix_endpoint, endpoint)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Map.put(:secret_key_base, endpoint.config(:secret_key_base))
  end

  # A request the router or a pipeline raised on still carries the headers
  # the pipelines set, which the endpoint's error page then sends.
  defp run(fun) do
    fun.()
  rescue
    error in Plug.Conn.WrapperError -> error.conn
  end

  defp policies(conn), do: Plug.Conn.get_resp_header(conn, @report_only)
  defp enforced(conn), do: Plug.Conn.get_resp_header(conn, @enforced)

  defp reports?(conn, expected),
    do: policies(conn) == [expected] and enforced(conn) -- [@phoenix_default] == []

  # The router's pipelines, which Phoenix compiles to public plug functions.
  defp pipelines(router) do
    for {name, 2} <- router.__info__(:functions), name not in [:call, :verified_route?], do: name
  end

  defp shell_routes(router) do
    pipelines = LagrangeWeb.Shell.Router.pipelines()

    for %{verb: :get, path: path} = route <- Phoenix.Router.routes(router),
        info = Phoenix.Router.route_info(router, "GET", sample(path), "localhost"),
        info != :error and Enum.any?(info.pipe_through, &(&1 in pipelines)),
        uniq: true,
        do: {route.path, sample(path)}
  end

  defp sample(path) do
    path
    |> String.split("/")
    |> Enum.map_join("/", fn
      ":" <> _param -> Ash.UUID.generate()
      "*" <> _glob -> "x"
      segment -> segment
    end)
  end

  describe "web-shell/FR-434/S1" do
    @tag scenario: "web-shell/FR-434/S1"
    test "each shell pipeline alone, a halting one included, reports the default once" do
      expected = default_policy()

      wrong =
        for name <- LagrangeWeb.Shell.Router.pipelines(),
            conn = run(fn -> apply(Router, name, [conn(), []]) end),
            not reports?(conn, expected),
            do: {name, policies(conn), enforced(conn)}

      assert Enum.sort(pipelines(Router)) == Enum.sort(LagrangeWeb.Shell.Router.pipelines())
      assert wrong == []
      assert %{halted: true} = run(fn -> Router.require_member(conn(), []) end)
    end

    @tag scenario: "web-shell/FR-434/S1"
    test "a static origin apart from the endpoint's is a source for what it serves" do
      static = LagrangeWeb.Shell.ContentSecurityPolicyTest.StaticEndpoint
      [policy] = conn(:get, "/", static) |> Router.browser_session([]) |> policies()
      policy = Map.new(directives(policy))

      for directive <- ~w(script-src style-src img-src font-src),
          do: assert("https://static.example" in policy[directive], directive)

      assert policy["connect-src"] == ["'self'", "wss://app.example"]
      refute "https://static.example" in policy["default-src"]
    end
  end

  describe "web-shell/FR-434/S2" do
    @tag scenario: "web-shell/FR-434/S2"
    test "every GET route mounted through a shell pipeline reports the default" do
      expected = default_policy()
      routes = shell_routes(Router)

      assert {"/sign-in", "/sign-in"} in routes
      assert Enum.any?(routes, fn {route, _path} -> String.starts_with?(route, "/catalog") end)

      wrong =
        for {route, path} <- routes,
            conn = run(fn -> Router.call(conn(:get, path), Router.init([])) end),
            not reports?(conn, expected),
            do: {route, conn.status, policies(conn), enforced(conn)}

      assert wrong == []
    end
  end

  describe "web-shell/FR-434/S3" do
    @tag scenario: "web-shell/FR-434/S3"
    test "every inline script of the root layout runs by hash and nothing else inline runs" do
      [policy] = run(fn -> Router.browser(conn(), []) end) |> policies()
      script_src = directives(policy) |> Map.new() |> Map.fetch!("script-src")
      scripts = inline_scripts()

      assert length(scripts) == 2
      for script <- scripts, do: assert(sha256(script) in script_src, script)
      refute "'unsafe-inline'" in script_src
      refute "'unsafe-eval'" in script_src
    end
  end

  describe "web-shell/FR-434/S4" do
    @tag scenario: "web-shell/FR-434/S4"
    test "csp: appends a product's sources and adds a directive the default lacks" do
      default = directives(default_policy())

      for conn <- [
            run(fn ->
              ExtendedRouter.call(conn(:get, "/organizations"), ExtendedRouter.init([]))
            end),
            run(fn -> ExtendedRouter.lagrange_layouts(conn(), []) end)
          ] do
        [policy] = policies(conn)
        policy = directives(policy)
        script_src = Map.new(policy)["script-src"]

        assert Map.new(policy)["frame-src"] == ["https://frames.example"]
        assert script_src == Map.new(default)["script-src"] ++ ["'sha256-X'"]

        assert Map.delete(Map.new(policy), "frame-src") ==
                 default
                 |> Map.new()
                 |> Map.delete("frame-src")
                 |> Map.put("script-src", script_src)
      end
    end
  end

  describe "web-shell/FR-434/S5" do
    @tag scenario: "web-shell/FR-434/S5"
    test "an endpoint's own policy, set ahead of the router, is the only one sent" do
      start_supervised!({Endpoint, secret_key_base: String.duplicate("e", 64)})

      for path <- ["/sign-in", "/organizations"] do
        conn = dispatch(build_conn(), Endpoint, :get, path, nil)
        assert enforced(conn) == [Endpoint.policy()], path
        assert policies(conn) == [], path
      end
    end
  end

  describe "web-shell/FR-434/S6" do
    @tag scenario: "web-shell/FR-434/S6"
    test "enforce_csp: true sends the default as the enforced policy instead" do
      expected = default_policy()

      wrong =
        for name <- [:lagrange_layouts | LagrangeWeb.Shell.Router.pipelines()],
            conn = run(fn -> apply(EnforcedRouter, name, [conn(), []]) end),
            enforced(conn) != [expected] or policies(conn) != [],
            do: {name, policies(conn), enforced(conn)}

      assert wrong == []
    end
  end
end
