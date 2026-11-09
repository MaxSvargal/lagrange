defmodule LagrangeWeb.Auth.SignInMethodsTest.PasswordOnly do
  @moduledoc "A product offering only the password, and registration by invitation."
  use Lagrange.Product

  identity do
    name("Password only")
    currency(:usd)
  end

  sign_in do
    methods([:password])
    registration(:invitation)
  end
end

defmodule LagrangeWeb.Auth.SignInMethodsTest.PasskeyOnly do
  @moduledoc "A product offering only passkeys."
  use Lagrange.Product

  identity do
    name("Passkey only")
    currency(:usd)
  end

  sign_in do
    methods([:passkey])
  end
end

# Defined before the test module: ExUnit starts an async module as soon as it
# is compiled, so a product defined after it may not exist yet when a test names it.
defmodule LagrangeWeb.Auth.SignInMethodsTest do
  @moduledoc "A product lists its sign-in methods, and the rest are off (`accounts/FR-059`)."
  # protects: a sign-in method or a registration the product left out still starting a session
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest

  require Ash.Query
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.User
  alias Lagrange.Accounts.User.Preparations.RefuseUnlistedMethod
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Auth.SignInMethodsTest.PasswordOnly

  @endpoint LagrangeWebKit.TestEndpoint

  defp passkey_sign_in do
    User
    |> Ash.Query.for_read(:sign_in_with_passkey, %{
      challenge_id: Ash.UUID.generate(),
      response: %{}
    })
    |> Ash.read_one()
  end

  defp refused_as_off?({:error, error}), do: off?(error)
  defp refused_as_off?(_result), do: false

  defp off?(%{caused_by: %{module: RefuseUnlistedMethod}}), do: true
  defp off?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &off?/1)
  defp off?(%{caused_by: cause}), do: off?(cause)
  defp off?(_error), do: false

  # The router itself, as `LagrangeWeb.RouterOptionsTest` asks it: the test
  # endpoint has no error page to render a 404 with.
  defp unknown_path?(method, path) do
    conn =
      build_conn(method, path)
      |> init_test_session(%{})
      |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
      |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))

    LagrangeWeb.Test.Router.call(conn, LagrangeWeb.Test.Router.init([]))
    false
  rescue
    error in Plug.Conn.WrapperError -> match?(%Phoenix.Router.NoRouteError{}, error.reason)
  end

  defp password_sign_in(user, password) do
    User
    |> AshAuthentication.Info.strategy!(:password)
    |> AshAuthentication.Strategy.action(:sign_in, %{
      "email" => to_string(user.email),
      "password" => password
    })
  end

  defp register(email) do
    User
    |> AshAuthentication.Info.strategy!(:password)
    |> AshAuthentication.Strategy.action(:register, %{
      "email" => email,
      "password" => "long enough password",
      "password_confirmation" => "long enough password"
    })
  end

  defp invitation_only?({:error, error}),
    do: Exception.message(error) =~ "registration is by invitation only"

  defp invitation_only?(_result), do: false

  defp account?(email) do
    User
    |> Ash.Query.filter(email == ^email)
    |> Ash.exists?(authorize?: false)
  end

  defp address, do: "person-#{System.unique_integer([:positive])}@example.test"

  @tag scenario: "accounts/FR-059/S1"
  test "an unlisted passkey cannot start a session, by route or by action" do
    with_config(:lagrange_kernel, product: PasswordOnly)

    assert unknown_path?(:get, "/auth/user/passkey/options")
    assert unknown_path?(:post, "/auth/user/passkey/sign_in")
    assert refused_as_off?(passkey_sign_in())
  end

  @tag scenario: "accounts/FR-059/S2"
  test "with no list every method stays on" do
    {user, password} = Generators.Accounts.confirmed_user()

    assert {:ok, %User{}} = password_sign_in(user, password)
    refute refused_as_off?(passkey_sign_in())
    refute unknown_path?(:get, "/auth/user/passkey/options")
    refute unknown_path?(:get, "/register")
  end

  @tag scenario: "accounts/FR-059/S3"
  test "closed registration hides the page and still admits an invited person" do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    invited = address()
    with_config(:lagrange_kernel, product: PasswordOnly)

    Lagrange.Accounts.Invitation
    |> Ash.Changeset.for_create(:invite, %{email: invited, tenant_id: tenant.id}, actor: inviter)
    |> Ash.create!()

    assert unknown_path?(:get, "/register")
    uninvited = address()
    assert invitation_only?(register(uninvited))
    # Created and waiting for its confirmation link, as any registration is.
    refute invitation_only?(register(invited))
    assert account?(invited)
    refute account?(uninvited)
  end

  test "an unlisted password refuses a correct password, and its routes are unknown" do
    {user, password} = Generators.Accounts.confirmed_user()
    with_config(:lagrange_kernel, product: LagrangeWeb.Auth.SignInMethodsTest.PasskeyOnly)

    assert refused_as_off?(password_sign_in(user, password))
    assert unknown_path?(:post, "/auth/user/password/sign_in")
    assert unknown_path?(:get, "/reset")
  end
end
