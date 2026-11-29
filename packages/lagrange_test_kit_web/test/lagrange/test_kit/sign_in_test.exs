defmodule Lagrange.TestKit.SignInTest do
  @moduledoc "`testing/FR-1183`: one helper signs a member in for a LiveView test."
  # protects: a member signed in by the helper mounts a members-only LiveView as that member and tenant, and a user with no tenant fails before any request
  use Lagrange.TestKitWeb.Fixture.ConnCase, async: true

  import Phoenix.LiveViewTest
  require Lagrange.TestKit.SignIn

  alias Lagrange.Platform.TestSupport.Generators.Accounts
  alias Lagrange.Platform.TestSupport.Generators.Tenancy
  alias Lagrange.TestKit.SignIn

  describe "testing/FR-1183/S1" do
    @describetag scenario: "testing/FR-1183/S1"

    @tag subject: "testing/FR-1183/S1"
    test "a member mounts a members-only LiveView", %{conn: conn} do
      tenant = Tenancy.active_tenant(name: "acme")
      {member, _password} = Accounts.confirmed_user()
      Accounts.membership(member, tenant)

      assert {:ok, view, _html} = SignIn.live_as(conn, member, "/members/me")

      assert view |> element("[data-part=email]") |> render() =~ to_string(member.email)
      assert view |> element("[data-part=tenant]") |> render() =~ "acme"
    end
  end

  describe "testing/FR-1183/S3" do
    @describetag scenario: "testing/FR-1183/S3"

    @tag subject: "testing/FR-1183/S3"
    test "a member with no tenant fails naming the user, before any request", %{conn: conn} do
      {user, _password} = Accounts.confirmed_user()
      ref = make_ref()
      test = self()
      handler = "fr1183-s3-#{inspect(ref)}"

      :telemetry.attach(
        handler,
        [:phoenix, :endpoint, :start],
        fn _event, _measurements, _meta, _config ->
          if self() == test, do: send(test, {:request, ref})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)

      error =
        assert_raise ArgumentError, fn -> SignIn.live_as(conn, user, "/members/me") end

      assert error.message =~ to_string(user.email)
      assert error.message =~ "no tenant was found"
      refute_received {:request, ^ref}
    end
  end

  describe "testing/FR-1183/S2" do
    @describetag scenario: "testing/FR-1183/S2"

    @tag subject: "testing/FR-1183/S2"
    test "a product's own sign-in function is called once with the conn and the member",
         %{conn: conn} do
      tenant = Tenancy.active_tenant(name: "acme")
      {member, _password} = Accounts.confirmed_user()
      Accounts.membership(member, tenant)

      signed = SignIn.sign_in(conn, member, sign_in: {__MODULE__, :product_sign_in})

      assert_received {:product_sign_in, ^member}
      refute_received {:product_sign_in, _}
      assert Plug.Conn.get_session(signed, "product_signed_in") == to_string(member.email)
    end

    @tag subject: "testing/FR-1183/S2/the-configured-function-signs-the-mount-in"
    test "the function the config names is called once and the mount runs as that member",
         %{conn: conn} do
      LagrangeTestKit.Config.with_config(:lagrange_test_kit_web,
        sign_in: {__MODULE__, :product_session}
      )

      tenant = Tenancy.active_tenant(name: "acme")
      {member, _password} = Accounts.confirmed_user()
      Accounts.membership(member, tenant)

      signed = SignIn.sign_in(conn, member)
      assert_received {:product_session, ^conn, ^member}
      refute_received {:product_session, _conn, _member}

      assert {:ok, view, _html} = live(signed, "/members/me")
      assert view |> element("[data-part=email]") |> render() =~ to_string(member.email)
    end

    @tag subject: "testing/FR-1183/S2/the-helper-is-the-default-of-sign-in-as"
    test "with no sign_in_as: named, the product's function signs a role in for the kits", %{
      conn: conn
    } do
      assert SignIn.sign_in_as() == nil

      LagrangeTestKit.Config.with_config(:lagrange_test_kit_web,
        sign_in: {__MODULE__, :product_role}
      )

      named = SignIn.sign_in_as()
      assert named == {SignIn, :sign_in}
      assert {signed, tenant_id} = SignIn.run_as(named, conn, :member)
      assert_received {:product_role, :member, ^tenant_id}

      assert {:ok, view, _html} = live(signed, "/members/me")
      assert view |> element("[data-part=email]") |> render() =~ "@"
    end

    @tag subject: "testing/FR-1183/a-role-is-no-member"
    test "a role signed in through the platform accounts fails naming it", %{conn: conn} do
      error =
        assert_raise ArgumentError, fn -> SignIn.sign_in(conn, :member, sign_in: :platform) end

      assert error.message =~ ":member is no member"
    end
  end

  @doc false
  def product_session(conn, member) do
    send(self(), {:product_session, conn, member})
    SignIn.sign_in(conn, member, sign_in: :platform)
  end

  @doc false
  def product_role(conn, role) do
    tenant = Tenancy.active_tenant()
    {member, _password} = Accounts.confirmed_user()
    Accounts.membership(member, tenant)
    send(self(), {:product_role, role, tenant.id})
    SignIn.sign_in(conn, member, sign_in: :platform)
  end

  @doc false
  def product_sign_in(conn, member) do
    send(self(), {:product_sign_in, member})

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session("product_signed_in", to_string(member.email))
  end
end
