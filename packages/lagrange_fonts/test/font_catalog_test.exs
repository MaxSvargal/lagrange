defmodule LagrangeFonts.FontCatalogTest do
  @moduledoc """
  The hostable-font catalog is embedded at compile time and its refresh is a
  pure function of the API body (`design/FR-017`). Nothing here
  reaches the network.
  """
  use ExUnit.Case, async: true

  alias LagrangeFonts.FontCatalog

  @tag subject: "LagrangeFonts.FontCatalog.hostable?/1"
  test "🔒 the embedded catalog is not empty and names the faces the fallback tables use" do
    assert map_size(FontCatalog.families()) > 100
    assert FontCatalog.hostable?("Inter")
    assert FontCatalog.hostable?("  source serif 4 ")
    refute FontCatalog.hostable?("Helvetica Neue")
  end

  @tag subject: "LagrangeFonts.FontCatalog.id/1"
  test "the package id is Fontsource's: lowercased, whitespace hyphenated" do
    assert FontCatalog.id("IBM Plex Mono") == "ibm-plex-mono"
    assert FontCatalog.id(" Source Serif 4 ") == "source-serif-4"
  end

  describe "render/1" do
    @tag subject: "LagrangeFonts.FontCatalog.render/1"
    test "🔒 keeps openly licensed families only, sorted by id, one per line" do
      fonts = [
        %{"id" => "zilla-slab", "family" => "Zilla Slab", "license" => "OFL-1.1"},
        %{"id" => "roboto", "family" => "Roboto", "license" => "Apache-2.0"},
        %{"id" => "trial-grotesk", "family" => "Trial Grotesk", "license" => "Proprietary"},
        %{"id" => "roboto", "family" => "Roboto", "license" => "Apache-2.0"},
        %{"family" => "No Id", "license" => "OFL-1.1"}
      ]

      body = FontCatalog.render(fonts)

      assert %{"source" => source, "families" => families} = Jason.decode!(body)
      assert source == FontCatalog.source()
      assert families == [["roboto", "Roboto"], ["zilla-slab", "Zilla Slab"]]
      assert body =~ ~s(\n    ["roboto","Roboto"],\n)
    end

    @tag subject: "LagrangeFonts.FontCatalog.path/0"
    test "the committed file is exactly what render/1 would write for its own pairs" do
      %{"families" => pairs} = FontCatalog.path() |> File.read!() |> Jason.decode!()

      fonts =
        Enum.map(pairs, fn [id, family] ->
          %{"id" => id, "family" => family, "license" => "ofl-1.1"}
        end)

      assert FontCatalog.render(fonts) == File.read!(FontCatalog.path())
    end
  end
end
