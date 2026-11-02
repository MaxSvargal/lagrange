defmodule Mix.Tasks.LagrangePayments.InstallTest do
  @moduledoc "The installer writes what was recorded (`platform/FR-098`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias Gatehouse.Tests.Golden

  @moduletag closure: :tree

  defp golden(name, files),
    do: Golden.check(name, files, Path.expand("../../golden", __DIR__))

  defp written(igniter) do
    for source <- Rewrite.sources(igniter.rewrite), into: %{} do
      {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}
    end
  end

  defp installed(files) do
    test_project(app_name: :shop_floor, files: files)
    |> Igniter.compose_task("lagrange_payments.install", [])
    |> written()
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/a-project-without-a-cart"
  test "a project without a cart" do
    golden("payments", installed(%{}))
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/a-project-with-a-cart"
  test "a project with a cart" do
    golden(
      "payments_cart",
      installed(%{"lib/shop_floor/cart.ex" => "defmodule ShopFloor.Cart do\nend\n"})
    )
  end
end
