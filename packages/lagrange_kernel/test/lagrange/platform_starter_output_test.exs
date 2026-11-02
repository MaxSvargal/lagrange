defmodule Lagrange.Platform.StarterOutputTest do
  @moduledoc "The starter and the extension write what was recorded (`platform/FR-098`)."
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Golden
  alias Lagrange.Platform.Starter
  alias Mix.Tasks.Lagrange.Gen.Extension

  @moduletag closure: :tree

  defp golden(name, files), do: Golden.check(name, files, Path.expand("../golden", __DIR__))

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-starter"
  test "the starter" do
    golden("starter", Starter.files("shop_floor"))
    golden("starter_packages", Starter.files("shop_floor", packages: "../packages"))
  end

  @tag subject: "platform/FR-087/a-starter-s-production-release-wires-its-driver"
  test "a starter's production config wires what its boot check asks for" do
    prod = Config.Reader.eval!("config/prod.exs", Starter.files("shop_floor")["config/prod.exs"])

    assert prod[:lagrange_engine][Lagrange.Engine.Roles.Model][:delegated_driver] ==
             Lagrange.ModelAccess.Cli
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-extension"
  test "the extension" do
    golden("extension", Extension.files("lagrange_shop"))

    golden(
      "extension_packages",
      Extension.files("lagrange_shop", packages: "..", capability: "shop")
    )
  end
end
