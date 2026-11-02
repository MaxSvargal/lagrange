defmodule LagrangeAdminKit.EndpointTest do
  @moduledoc """
  What `use LagrangeAdminKit.Endpoint` gives a product with no wiring of its own
  (`admin-console/FR-061`, `admin-console/FR-001`), asked of the kit's own
  endpoint and of one compiled with the `force_ssl` a production build sets.
  """
  # Sync: :lagrange_kernel repo -- the health plug reads the configured repo, which a test replaces
  use LagrangeAdminKit.ConnCase, async: false

  defmodule DownRepo do
    @moduledoc false
    def query(_sql, _params, _opts), do: {:error, :econnrefused}
  end

  @forced LagrangeAdminKit.EndpointTest.Forced
  @session Application.compile_env!(:lagrange_admin_kit, [
             LagrangeAdminKit.TestEndpoint,
             :session_options
           ])

  defp mount(module, endpoint_config) do
    LagrangeTestKit.State.global_config(:lagrange_admin_kit, [{module, endpoint_config}])

    Code.compile_string("""
    defmodule #{inspect(module)} do
      use LagrangeAdminKit.Endpoint,
        otp_app: :lagrange_admin_kit,
        router: LagrangeAdminKit.Router,
        product_admin: nil,
        studio: {:lagrange_admin_kit, LagrangeAdminKit.TestStudio},
        gallery: {:lagrange_admin_kit, LagrangeAdminKit.TestGallery}

      def session_options, do: @session_options
    end
    """)

    module
  end

  defp endpoint_config,
    do: Application.fetch_env!(:lagrange_admin_kit, LagrangeAdminKit.TestEndpoint)

  defp forced do
    mount(
      @forced,
      Keyword.put(endpoint_config(), :force_ssl, rewrite_on: [:x_forwarded_proto], hsts: true)
    )

    start_supervised!(@forced)
    @forced
  end

  defp over(conn, endpoint, host, method \\ :get) do
    Phoenix.ConnTest.dispatch(%{conn | host: host}, endpoint, method, "/health")
  end

  describe "admin-console/FR-061/S1" do
    @tag subject: "LagrangeAdminKit.Endpoint/health-answers-a-visitor-with-no-session"
    test "a visitor with no session on any host reads the repo's answer and nothing else", %{
      conn: conn
    } do
      for host <- ["admin.lagrange.test", "somewhere.else.test"], method <- [:get, :head] do
        answered = over(conn, @endpoint, host, method)

        assert answered.status == 200
        assert get_resp_header(answered, "cache-control") == ["no-store"]
        assert get_resp_header(answered, "set-cookie") == []
        assert get_resp_header(answered, "x-request-id") == []
      end

      assert over(conn, @endpoint, "admin.lagrange.test").resp_body == "ok"
    end
  end

  describe "admin-console/FR-061/S2" do
    @tag subject: "LagrangeAdminKit.Endpoint/health-names-the-repo-when-it-is-down"
    test "a repo that is down answers 503 naming the repo", %{conn: conn} do
      with_config(:lagrange_kernel, repo: DownRepo)

      answered = over(conn, @endpoint, "admin.lagrange.test")

      assert answered.status == 503
      assert answered.resp_body == "unavailable: repo"
    end
  end

  describe "admin-console/FR-061/S3" do
    @tag subject: "LagrangeAdminKit.Endpoint/health-behind-the-proxy-and-on-plain-http"
    test "under force_ssl both probes answer behind the proxy and on loopback, and a public plain http request is sent to https",
         %{conn: conn} do
      endpoint = forced()
      proxied = put_req_header(conn, "x-forwarded-proto", "https")

      behind_proxy = over(proxied, endpoint, "admin.lagrange.test")
      assert {behind_proxy.status, behind_proxy.resp_body} == {200, "ok"}
      assert [_] = get_resp_header(behind_proxy, "strict-transport-security")

      assert over(conn, endpoint, "127.0.0.1").status == 200
      assert over(conn, endpoint, "localhost").status == 200

      serving =
        Phoenix.ConnTest.dispatch(
          %{conn | host: "127.0.0.1"},
          endpoint,
          :get,
          "/_lagrange/serving"
        )

      assert serving.status == 200

      refused = over(conn, endpoint, "admin.lagrange.test")
      assert refused.status == 301
      assert [location] = get_resp_header(refused, "location")
      assert String.starts_with?(location, "https://")
      assert refused.resp_body == ""
    end
  end

  describe "admin-console/FR-001/S3" do
    @tag subject: "LagrangeAdminKit.Endpoint/session-options-hold-the-origin-cookie"
    test "whatever the product configures, the cookie is host-only, Secure, HttpOnly and Strict" do
      options =
        LagrangeAdminKit.Endpoint.session_options(:shop,
          key: "_shop_admin",
          signing_salt: "s",
          encryption_salt: "e",
          domain: "shop.test",
          same_site: "Lax",
          secure: false,
          http_only: false
        )

      assert options[:store] == :cookie
      assert options[:key] == "_shop_admin"
      assert options[:signing_salt] == "s"
      assert options[:encryption_salt] == "e"
      assert options[:same_site] == "Strict"
      assert options[:secure] == true
      assert options[:http_only] == true
      refute Keyword.has_key?(options, :domain)
    end

    @tag subject: "LagrangeAdminKit.Endpoint/a-product-with-no-session-config-is-encrypted"
    test "a mount with no session options gets a signed and encrypted cookie of its own" do
      module =
        mount(
          LagrangeAdminKit.EndpointTest.Unconfigured,
          Keyword.delete(endpoint_config(), :session_options)
        )

      options = module.session_options()

      assert options[:key] == "_lagrange_admin_kit_admin_key"
      assert is_binary(options[:signing_salt])
      assert is_binary(options[:encryption_salt])
      assert options[:signing_salt] != options[:encryption_salt]
      assert Plug.Session.init(options)
    end

    @tag subject: "LagrangeAdminKit.Endpoint/the-kit-endpoint-keeps-the-configured-keys"
    test "configured keys and salts stay, so a live cookie survives taking this kit" do
      assert Keyword.take(LagrangeAdminKit.Endpoint.session_options(:any, @session), [
               :key,
               :signing_salt,
               :encryption_salt
             ])
             |> Enum.sort() ==
               @session |> Keyword.take([:key, :signing_salt, :encryption_salt]) |> Enum.sort()
    end

    @tag subject: "LagrangeAdminKit.Endpoint/the-sign-in-response-sets-the-hardened-cookie"
    test "a real response's cookie carries the flags", %{conn: conn} do
      [cookie] =
        conn
        |> get("/sign-in")
        |> get_resp_header("set-cookie")
        |> Enum.filter(&String.starts_with?(&1, "_lagrange_admin_kit_key="))

      assert cookie =~ "secure"
      assert cookie =~ "HttpOnly"
      assert cookie =~ "SameSite=Strict"
      refute cookie =~ "domain="
    end
  end

  describe "admin-console/FR-001/S4" do
    @tag subject: "LagrangeAdminKit.Endpoint/an-open-live-socket-fails-to-compile"
    test "a mount that turns the socket's origin check off fails to compile" do
      assert_raise ArgumentError, ~r/check_origin/, fn ->
        mount(
          LagrangeAdminKit.EndpointTest.OpenSocket,
          Keyword.put(endpoint_config(), :check_origin, false)
        )
      end
    end
  end
end
