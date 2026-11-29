defmodule Lagrange.Hosting.ProdExampleEnvTest do
  @moduledoc """
  The example env satisfies every row a product with hosting and every
  extension in hosting's dependencies requires in `:prod` (`testing/FR-1463`).
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Names
  alias Lagrange.Product.Runtime

  defmodule Port do
    @moduledoc false
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_hosting

    identity do
      name("FR-1463")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension,
        options: [product: Lagrange.Hosting.ProdExampleEnvTest.Port]
      )

      extension(Lagrange.ModelAccess.Extension)
      extension(Lagrange.Storage.Extension)
      extension(Lagrange.Billing.Extension)
    end
  end

  defp key(config, app, module), do: config |> Keyword.fetch!(app) |> Keyword.fetch!(module)

  @tag subject: "testing/FR-1463/S1"
  test "every framework row is satisfied" do
    env = Names.example_env(Product, :prod)
    assert Map.has_key?(env, "SANDBOX_CREDENTIAL_KEY")
    with_env(env)

    config = Runtime.config(Product, :prod)

    assert :ok ==
             config
             |> key(:lagrange_resource, Lagrange.Resource.Secrets)
             |> Keyword.fetch!(:key)
             |> Lagrange.Resource.Secrets.Key.check()

    sandbox = config |> key(:ash_sandbox, AshSandbox.EncryptedSecret) |> Keyword.fetch!(:key)
    assert {:ok, <<_::256>>} = Base.decode64(sandbox)
  end
end
