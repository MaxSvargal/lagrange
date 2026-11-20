defmodule Lagrange.Product.UpgradeWebKitNamesTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  alias Lagrange.Product.Upgrade

  @names [
    {LagrangeWeb.Shell.Router, LagrangeWeb.Router},
    {LagrangeWeb.Shell.Hooks, LagrangeWeb.Hooks},
    {LagrangeWeb.Shell.Live.RunFeed, LagrangeWeb.RunFeed}
  ]

  @router """
  defmodule TestWeb.Router do
    use Phoenix.Router
    require LagrangeWeb.Shell.Router

    LagrangeWeb.Shell.Router.studio_routes()
  end
  """

  @live """
  defmodule TestWeb.StudioLive do
    use Phoenix.LiveView
    alias LagrangeWeb.Shell.Live.RunFeed

    on_mount {LagrangeWeb.Shell.Hooks, :sandbox}

    def mount(_params, _session, socket), do: {:ok, RunFeed.attach(socket)}
  end
  """

  @files %{"lib/test_web/router.ex" => @router, "lib/test_web/studio_live.ex" => @live}

  @tag scenario: "web-shell/FR-445/S1"
  test "the upgrade renames a product's references" do
    igniter = test_project(files: @files) |> Upgrade.rename(@names)

    router = content(igniter, "lib/test_web/router.ex")
    live = content(igniter, "lib/test_web/studio_live.ex")

    assert router =~ "LagrangeWeb.Router.studio_routes()"
    assert live =~ "alias LagrangeWeb.RunFeed"
    assert live =~ "{LagrangeWeb.Hooks, :sandbox}"
    refute router <> live =~ "Shell"
  end

  @tag scenario: "web-shell/FR-445/S2"
  test "the upgrade is idempotent" do
    test_project(files: @files)
    |> Upgrade.rename(@names)
    |> apply_igniter!()
    |> Upgrade.rename(@names)
    |> assert_unchanged()
  end

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
end
