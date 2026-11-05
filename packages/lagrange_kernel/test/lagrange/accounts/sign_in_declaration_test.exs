defmodule Lagrange.Accounts.SignInDeclarationTest.PasswordOnly do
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

defmodule Lagrange.Accounts.SignInDeclarationTest do
  @moduledoc "The product declaration's `sign_in` section (`accounts/FR-059`)."
  # protects: a product that declares no sign-in section losing a method or registration it has today
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.SignIn
  alias Lagrange.Accounts.SignInDeclarationTest.PasswordOnly
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  @tag scenario: "accounts/FR-059/S2"
  test "a product with no sign-in section keeps every method and open registration" do
    with_config(:lagrange_kernel, product: Lagrange.Platform.Test.FixtureProduct)
    {user, password} = Generators.Accounts.confirmed_user()

    assert Enum.all?([:password, :passkey], &SignIn.method?/1)
    assert SignIn.open_registration?()

    strategy = AshAuthentication.Info.strategy!(User, :password)

    assert {:ok, %User{}} =
             AshAuthentication.Strategy.action(strategy, :sign_in, %{
               "email" => to_string(user.email),
               "password" => password
             })
  end

  @tag subject: "Lagrange.Accounts.SignInDeclaration/declared-section-lists-only-its-methods"
  test "a declared section lists only its methods and closes registration" do
    with_config(:lagrange_kernel, product: PasswordOnly)

    assert SignIn.method?(:password)
    refute SignIn.method?(:passkey)
    refute SignIn.open_registration?()
  end
end
