defmodule Lagrange.Hosting.VariableNamesTest do
  @moduledoc "The tenant cluster, the platform's database and a generated app's contract stay apart (`deployment/FR-122/S3`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.Credentials.Credential
  alias Lagrange.Platform.Release.Database
  alias Lagrange.Product.Names
  alias Lagrange.Product.Runtime

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-122/S3"

  defmodule Port do
    @moduledoc false
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_hosting

    identity do
      name("FR-122")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension,
        options: [product: Lagrange.Hosting.VariableNamesTest.Port]
      )
    end
  end

  @platform "ecto://platform:p@platform.example/platform"

  setup do
    with_env(
      DATABASE_URL: @platform,
      LAGRANGE_DB_HOST: "platform-test.example",
      LAGRANGE_DB_SUPERUSER: "platform_super",
      LAGRANGE_TENANT_DB_HOST: "tenant.example",
      LAGRANGE_TENANT_DB_PORT: "5434",
      LAGRANGE_TENANT_DB_USERNAME: "tenant_provisioner",
      LAGRANGE_TENANT_DB_SUPERUSER: "tenant_super"
    )
  end

  defp at(config, app), do: Keyword.get(config, app, [])

  defp tenant(config), do: config |> at(:lagrange_hosting) |> Keyword.fetch!(:sandbox_database)

  defp contract(workspace) do
    {:ok, path} =
      Credentials.install(workspace, %Credential{
        host: "tenant.example",
        host_from_sandbox: "tenant-from-sandbox.example",
        port: 5434,
        database: "app_db",
        role: "app_role",
        secret: "app-secret"
      })

    for line <- path |> File.read!() |> String.split("\n", trim: true),
        into: %{},
        do: line |> String.split("=", parts: 2) |> List.to_tuple()
  end

  @tag subject: "deployment/FR-122/S3"
  test "the tenant cluster reads its own variables, and the platform's database reads none of them" do
    config = Runtime.config(Product, :dev)

    assert [hostname: "tenant.example", port: 5434, username: "tenant_provisioner"] =
             config |> tenant() |> Enum.sort()

    refute inspect(at(config, :lagrange_kernel)) =~ "tenant"
  end

  @tag subject: "deployment/FR-122/S3/an-absolute-tenant-host-is-a-socket-dire"
  test "an absolute tenant host is a socket directory" do
    with_env(LAGRANGE_TENANT_DB_HOST: "/run/tenant-pgbouncer")

    assert [port: 5434, socket_dir: "/run/tenant-pgbouncer", username: "tenant_provisioner"] =
             Product |> Runtime.config(:dev) |> tenant() |> Enum.sort()
  end

  @tag subject: "deployment/FR-122/S3/no-platform-variable-is-the-tenant-s-or"
  test "no platform variable is the tenant's or a generated app's", %{tmp_dir: workspace} do
    variables = Product |> Names.variables() |> Enum.map(& &1.variable)
    tenant = Enum.filter(variables, &String.starts_with?(&1, "LAGRANGE_TENANT_DB_"))

    assert Enum.sort(tenant) ==
             ~w(LAGRANGE_TENANT_DB_HOST LAGRANGE_TENANT_DB_PORT LAGRANGE_TENANT_DB_USERNAME)

    assert MapSet.disjoint?(MapSet.new(variables), MapSet.new(Map.keys(contract(workspace))))
  end

  @tag subject: "deployment/FR-122/S3/a-generated-app-connects-through-its-con"
  test "a generated app connects through its contract, on the tenant cluster only",
       %{tmp_dir: workspace} do
    env = contract(workspace)

    assert env["LAGRANGE_DB_HOST"] == "tenant-from-sandbox.example"
    refute Enum.any?(Map.values(env), &(&1 =~ "platform"))
  end

  @tag subject: "deployment/FR-122/S3/the-tenant-cluster-s-former-names-resolv"
  test "the tenant cluster's former names resolve against the product's app" do
    former = Product |> Names.variables() |> Enum.flat_map(& &1.former)

    assert "LAGRANGE_HOSTING_DB_HOST" in former
    assert "LAGRANGE_HOSTING_SANDBOX_DB_USERNAME" in former
  end

  @tag subject: "deployment/FR-122/S3/the-bootstrap-superuser-comes-from-the-v"
  test "the bootstrap superuser comes from the variables of the server its caller names" do
    platform = Database.superuser_config(hostname: "platform.example")
    tenant = Database.superuser_config([hostname: "tenant.example"], prefix: "LAGRANGE_TENANT_DB")

    assert platform[:username] == "platform_super"
    assert platform[:hostname] == "platform.example"
    assert tenant[:username] == "tenant_super"
    assert tenant[:hostname] == "tenant.example"
  end
end
