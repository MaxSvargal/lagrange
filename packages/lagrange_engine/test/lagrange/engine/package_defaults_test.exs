defmodule Lagrange.Engine.PackageDefaultsTest do
  @moduledoc """
  A product sets no engine or kernel key beyond its product and repo
  (`platform/FR-085/S1`). The starter is that product; `Ops.Starter.check/1`
  builds its release, boots it and runs its pipeline test.
  """
  use ExUnit.Case, async: true

  @starter Path.expand("../../../../lagrange_kernel/priv/templates/starter", __DIR__)

  @tag scenario: "platform/FR-085/S1"
  @tag subject: "platform/FR-085/S1/starter-names-product-and-repo"
  test "the starter's config names only the product and the repo" do
    for env <- [:test, :prod] do
      config = Config.Reader.read!(Path.join(@starter, "config/config.exs"), env: env)

      assert config |> Keyword.fetch!(:lagrange_kernel) |> Keyword.keys() |> Enum.sort() ==
               [:product, :repo]

      refute Keyword.has_key?(config, :lagrange_engine)
    end
  end

  @tag scenario: "platform/FR-085/S1"
  @tag subject: "platform/FR-085/S1/product-sets-nothing"
  test "the engine answers its own keys with nothing set" do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.delete(Lagrange.Engine.Config.all(), :pubsub)
    })

    assert Lagrange.Engine.Config.pubsub() == Lagrange.Engine.PubSub
  end

  @tag subject: "platform/FR-067/the-engine-starts-its-default-pubsub"
  test "the engine's supervisor runs the PubSub the engine defaults to" do
    :ok = Phoenix.PubSub.subscribe(Lagrange.Engine.PubSub, "package-defaults")
    :ok = Phoenix.PubSub.broadcast(Lagrange.Engine.PubSub, "package-defaults", :heard)

    assert_receive :heard
  end
end
