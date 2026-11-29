defmodule Mix.Tasks.LagrangeWebKitUpgradeTest do
  @moduledoc """
  The web kit's upgrader moves a product onto the kit's event and header
  names and the platform's serving path, and leaves the product's own names
  (`web-shell/FR-417`).
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1, assert_unchanged: 1]

  @events """
  window.addEventListener("axonn:show-modal", open)
  window.addEventListener("phx:axonn:close-dialog", close)
  this.pushEvent("axonn:hand-back", {})
  """

  @test """
  defmodule TestWeb.BindTest do
    test "refused", %{conn: conn} do
      assert get_resp_header(conn, "x-axonn-binding-error") == ["refused"]
      assert get(conn, "/_axonn/serving").status == 200
      assert conn.req_cookies["_axonn_passkey"]
    end
  end
  """

  @caddy """
  example.com {
  \treverse_proxy {
  \t\thealth_uri /_axonn/serving
  \t}
  }
  """

  defp upgrade(files) do
    [files: files]
    |> test_project()
    |> Igniter.compose_task("lagrange_web_kit.upgrade", ["old", "new"])
  end

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  defp files,
    do: %{
      "assets/js/ui/events.js" => @events,
      "test/test_web/bind_test.exs" => @test,
      "ops/caddy/Caddyfile" => @caddy
    }

  @tag subject: "web-shell/FR-417/S1"
  test "the kit's event and header are rewritten" do
    igniter = upgrade(files())

    assert content(igniter, "assets/js/ui/events.js") =~ ~s("lagrange:show-modal")
    assert content(igniter, "assets/js/ui/events.js") =~ ~s("phx:lagrange:close-dialog")
    assert content(igniter, "test/test_web/bind_test.exs") =~ ~s("x-lagrange-binding-error")
  end

  @tag subject: "web-shell/FR-417/S2"
  test "a product's own event is left alone" do
    assert content(upgrade(files()), "assets/js/ui/events.js") =~ ~s("axonn:hand-back")
  end

  @tag subject: "web-shell/FR-417/S4"
  test "the health check moves to the platform's path and the cookie stays" do
    igniter = upgrade(files())

    assert content(igniter, "ops/caddy/Caddyfile") =~ "health_uri /_lagrange/serving"
    test = content(igniter, "test/test_web/bind_test.exs")
    assert test =~ ~s{get(conn, "/_lagrange/serving")}
    assert test =~ ~s{conn.req_cookies["_axonn_passkey"]}
  end

  @mix """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", aliases: aliases()]

    defp aliases do
      [
        "assets.build": ["compile", "tailwind test", "esbuild test"],
        "assets.deploy": ["tailwind test --minify", "phx.digest"]
      ]
    end
  end
  """

  @app_css """
  @import "tailwindcss" source(none);
  @source "../js";
  """

  @tag subject: "platform/FR-321/S4"
  test "the upgrade wires the sources file once" do
    files = %{"mix.exs" => @mix, "assets/css/app.css" => @app_css, ".gitignore" => "/_build/\n"}
    once = upgrade(files)
    paths = Map.keys(files)
    twice = paths |> Map.new(&{&1, content(once, &1)}) |> upgrade()

    css = content(twice, "assets/css/app.css")
    assert length(String.split(css, ~s(@import "./lagrange_sources.css";))) == 2
    assert css =~ ~s|source(none);\n@import "./lagrange_sources.css";\n@source|

    ignore = content(twice, ".gitignore") |> String.split("\n")
    assert Enum.count(ignore, &(&1 == "**/assets/css/lagrange_sources.css")) == 1

    mix = content(twice, "mix.exs")

    assert mix =~
             ~s("assets.build": ["compile", "lagrange_web_kit.sources", "tailwind test", "esbuild test"])

    assert mix =~ ~s("assets.deploy": ["lagrange_web_kit.sources", "tailwind test --minify")
    assert length(String.split(mix, "lagrange_web_kit.sources")) == 3
  end

  @tag subject: "web-shell/FR-417/S3"
  test "a second run writes no file" do
    once = upgrade(files())
    rewritten = Map.new(Map.keys(files()), &{&1, content(once, &1)})

    rewritten |> upgrade() |> assert_unchanged()
  end
end
