defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageRolesTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-011/S1` -- there is one package tree.
  `platform/FR-011/S2` -- every package has exactly one role.
  `platform/FR-011/S3` -- a package a tenant installs reaches into no framework.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @roles [:framework, :platform, :library, :tenant_runtime, :platform_client]
  @installable [:library, :tenant_runtime, :platform_client]
  @moved ~w(gen app ai payments test_kit)
  @product_apps ~w(axonn axonn_web axonn_admin reelsberry)

  defp layers do
    {config, _} = Code.eval_file(Path.join(@root, "ops/layers.exs"))
    config.layers
  end

  defp packages do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        do: mix |> Path.dirname() |> Path.basename()
  end

  defp roles_of(package, layers) do
    for role <- @roles, "packages/#{package}/" in Keyword.get(layers, role, []), do: role
  end

  defp deps(package) do
    source = File.read!(Path.join([@root, "packages", package, "mix.exs"]))
    for [_, name] <- Regex.scan(~r/\{:([a-z_]+),/, source), do: name
  end

  @tag scenario: "platform/FR-011/S1"
  test "there is no sdk tree and the former sdk packages are packages" do
    refute File.exists?(Path.join(@root, "sdk"))
    names = packages()

    for suffix <- @moved do
      assert Enum.any?(names, &String.ends_with?(&1, "_" <> suffix)), suffix
    end

    assert Enum.any?(names, &String.starts_with?(&1, "gatehouse"))
  end

  @tag scenario: "platform/FR-011/S2"
  test "every Mix package is in exactly one role list" do
    layers = layers()

    for package <- packages() do
      assert length(roles_of(package, layers)) == 1,
             "#{package}: #{inspect(roles_of(package, layers))}"
    end

    for role <- [:tenant_runtime, :platform_client] do
      assert Enum.any?(packages(), &(roles_of(&1, layers) == [role])), "no #{role} package"
    end
  end

  @tag scenario: "platform/FR-011/S3"
  test "no installable package depends on a framework or platform package or a product app" do
    layers = layers()
    by_role = Enum.group_by(packages(), &List.first(roles_of(&1, layers)))
    forbidden = Map.get(by_role, :framework, []) ++ Map.get(by_role, :platform, [])

    for role <- @installable, package <- Map.get(by_role, role, []) do
      assert Enum.filter(deps(package), &(&1 in forbidden or &1 in @product_apps)) == [],
             package
    end
  end
end
