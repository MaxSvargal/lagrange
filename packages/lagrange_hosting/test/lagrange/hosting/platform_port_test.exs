defmodule Lagrange.Hosting.PlatformPortTest do
  @moduledoc "Hosting is the default hosting port (`platform/FR-231`)."
  # Sync: app_env -- the product and the engine's hooks are app env.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Ports.Workspace

  defmodule Hosted do
    use Lagrange.Product

    identity do
      name("Hosted")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defmodule Bare do
    use Lagrange.Product

    identity do
      name("Bare")
      currency(:usd)
    end

    extensions do
    end
  end

  defmodule Own do
    def registries, do: [{:own, :registry}]
  end

  @tag scenario: "platform/FR-231/S1"
  @tag subject: "platform/FR-231/S1/no-product-adapter"
  test "with hosting registered and no port configured, hosting's adapter answers" do
    with_config(:lagrange_kernel, product: Hosted)

    assert Workspace.registries() == [{Lagrange.Hosting.StatusWatcher.Registry, :sandbox_watcher}]
  end

  @tag subject: "platform/FR-231/without-hosting-nothing-is-hosted"
  test "without hosting registered, nothing is hosted" do
    with_config(:lagrange_kernel, product: Bare)

    assert Workspace.registries() == []
  end

  @tag subject: "platform/FR-231/a-configured-port-wins"
  test "a port the product configures wins" do
    with_config(:lagrange_kernel, product: Hosted)
    with_config(:lagrange_engine, [{Lagrange.Engine, hooks: [hosting: Own]}])

    assert Workspace.registries() == [{:own, :registry}]
  end
end
