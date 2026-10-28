defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageDependencyRolesTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-011/S5` -- every package depends only on the roles its own role allows.
  An optional compile-time dependency (an installer's hook) is not one.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @roles [:framework, :platform, :library, :tenant_runtime, :platform_client]
  @product_apps ~w(axonn axonn_web axonn_admin reelsberry)
  @allowed %{
    library: [:library],
    tenant_runtime: [:library, :tenant_runtime],
    platform_client: [:library, :tenant_runtime],
    platform: [:library, :tenant_runtime, :platform],
    framework: [:library, :tenant_runtime, :platform, :framework]
  }

  @tag scenario: "platform/FR-011/S5"
  test "no package depends on a role above its own or on a product app" do
    {config, _} = Code.eval_file(Path.join(@root, "ops/layers.exs"))

    role_of =
      for role <- @roles,
          "packages/" <> rest <- Keyword.get(config.layers, role, []),
          into: %{},
          do: {String.trim_trailing(rest, "/"), role}

    bad =
      for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
          package = mix |> Path.dirname() |> Path.basename(),
          Map.has_key?(role_of, package),
          [line, dep] <- Regex.scan(~r/\{:([a-z_]+),[^}]*\}/, File.read!(mix)),
          not (line =~ "optional: true" and line =~ "runtime: false"),
          dep != package,
          dep in @product_apps or
            (Map.has_key?(role_of, dep) and role_of[dep] not in @allowed[role_of[package]]),
          do: "#{package} (#{role_of[package]}) -> #{dep} (#{role_of[dep] || :app})"

    assert Enum.uniq(bad) == []
  end
end
