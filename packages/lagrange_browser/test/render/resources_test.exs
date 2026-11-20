defmodule LagrangeBrowser.Render.ResourcesTest do
  @moduledoc """
  The render prefetch, offline: what it extracts from a document, how it
  follows a stylesheet one level, where it stops, and that a refusal becomes a
  note rather than a failed render. The fetch is injected; nothing here
  touches the network.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the render prefetch goes one level deep, within a cap, noting refusals

  alias LagrangeBrowser.Render.Resources

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp ok(body, type, status \\ 200),
    do: {:ok, %{status: status, headers: %{"content-type" => [type]}, body: body}}

  # Answers from a map and reports every URL it was asked for.
  defp fetch(answers) do
    test = self()

    fn url, opts ->
      send(test, {:fetched, url, opts})
      Map.get(answers, url, ok("x", "image/png"))
    end
  end

  describe "extract/1" do
    @tag subject: "LagrangeBrowser.Render.Resources.extract/1/finds-absolute-urls-markup-css"
    test "finds absolute URLs in markup and CSS, stylesheets and scripts first" do
      html = """
      <html><head>
        <link rel="preconnect" href="https://fonts.gstatic.com">
        <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;700&amp;display=swap">
        <link rel="icon" href="/favicon.ico">
        <script src="https://cdn.tailwindcss.com"></script>
        <style>
          @import url('https://example.com/extra.css');
          .hero { background: url("https://images.example.com/hero.jpg") }
          .logo { background: url(data:image/png;base64,AAAA) }
        </style>
      </head><body>
        <img src="https://images.example.com/a.jpg#frag"
             srcset="https://images.example.com/a-1x.jpg 1x, https://images.example.com/a-2x.jpg 2x">
        <img src="relative.png">
        <video poster="//cdn.example.com/poster.jpg"></video>
        <div style="background-image:url('https://images.example.com/card.png')"></div>
        <svg><image href="https://images.example.com/vector.png"/></svg>
      </body></html>
      """

      assert %{critical: critical, assets: assets} = Resources.extract(html)

      assert critical == [
               "https://fonts.googleapis.com/css2?family=Inter:wght@400;700&display=swap",
               "https://example.com/extra.css",
               "https://cdn.tailwindcss.com"
             ]

      assert assets == [
               "https://images.example.com/hero.jpg",
               "https://images.example.com/card.png",
               "https://images.example.com/a.jpg",
               "https://images.example.com/a-1x.jpg",
               "https://images.example.com/a-2x.jpg",
               "https://cdn.example.com/poster.jpg",
               "https://images.example.com/vector.png"
             ]
    end

    @tag subject: "LagrangeBrowser.Render.Resources.extract/1/preconnect-hint-relative-url-not"
    test "a preconnect hint and a relative URL are not resources" do
      html =
        ~s(<link rel="preconnect" href="https://x.test"><img src="a.png"><a href="https://y.test">y</a>)

      assert Resources.extract(html) == %{critical: [], assets: []}
    end
  end

  describe "stylesheet_urls/2" do
    @tag subject: "LagrangeBrowser.Render.Resources.stylesheet_urls/2"
    test "resolves url() and @import against the stylesheet, skipping data: URIs" do
      css = """
      @import "print.css";
      @font-face { src: url(https://fonts.gstatic.com/s/inter/v1/a.woff2) format('woff2'); }
      .a { background: url('../img/b.png') }
      .c { background: url(data:image/gif;base64,R0lGOD) }
      """

      assert Resources.stylesheet_urls(css, "https://site.test/css/main.css") == [
               "https://site.test/css/print.css",
               "https://fonts.gstatic.com/s/inter/v1/a.woff2",
               "https://site.test/img/b.png"
             ]
    end
  end

  describe "modules/1, module_specifiers/1 and resolve_specifier/3" do
    @three "https://cdn.jsdelivr.net/npm/three@0.186.1/build/three.module.js"
    @addons "https://cdn.jsdelivr.net/npm/three@0.186.1/examples/jsm/"
    @importmap %{"three" => @three, "three/addons/" => @addons}

    @tag subject: "LagrangeBrowser.Render.Resources.modules/1"
    test "an importmap's whole-file targets and inline imports are entries" do
      html = """
      <script type="importmap">
        {"imports": {"three": "#{@three}", "three/addons/": "#{@addons}", "local": "./local.js"}}
      </script>
      <script type="module">
        import * as THREE from "three";
        import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
        import "./relative.js";
      </script>
      <script type="module" src="https://esm.test/app.js"></script>
      <link rel="modulepreload" href="https://esm.test/chunk.js">
      <script src="https://cdn.test/classic.js"></script>
      """

      assert %{importmap: importmap, entries: entries, seeds: seeds} = Resources.modules(html)
      assert importmap == @importmap
      assert entries == [@three, @addons <> "controls/OrbitControls.js"]
      assert seeds == entries ++ ["https://esm.test/app.js", "https://esm.test/chunk.js"]
    end

    @tag subject: "LagrangeBrowser.Render.Resources.module_specifiers/1"
    test "static, re-exported and literal dynamic imports, minified or not" do
      source = """
      import{a as b}from"./three.core.js";import * as T from './x.js'
      import "side-effect";
      export * from "./all.js"; export { c } from '../up.js'
      const m = await import("./lazy.js"); import.meta.url;
      const s = "not import('x') really"; foo.import("./method.js")
      """

      assert Resources.module_specifiers(source) == [
               "./three.core.js",
               "./x.js",
               "side-effect",
               "./all.js",
               "../up.js",
               "./lazy.js",
               "x"
             ]
    end

    @tag subject: "LagrangeBrowser.Render.Resources.resolve_specifier/3"
    test "relative against the module, bare through the importmap, absolute on its origin" do
      base = @three

      assert Resources.resolve_specifier("./three.core.js", base, @importmap) ==
               "https://cdn.jsdelivr.net/npm/three@0.186.1/build/three.core.js"

      assert Resources.resolve_specifier("/npm/x@1/+esm", base, @importmap) ==
               "https://cdn.jsdelivr.net/npm/x@1/+esm"

      assert Resources.resolve_specifier("three", base, @importmap) == @three

      assert Resources.resolve_specifier("three/addons/loaders/GLTFLoader.js", base, @importmap) ==
               @addons <> "loaders/GLTFLoader.js"

      assert Resources.resolve_specifier("https://cdn.jsdelivr.net/npm/y", base, @importmap) ==
               "https://cdn.jsdelivr.net/npm/y"

      assert Resources.resolve_specifier("https://evil.test/y.js", base, @importmap) == nil
      assert Resources.resolve_specifier("unmapped", base, @importmap) == nil
      assert Resources.resolve_specifier("node:fs", base, @importmap) == nil
      assert Resources.resolve_specifier("./a.js", nil, @importmap) == nil
    end
  end

  describe "prefetch/3" do
    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/walks-es-module-graph-from"
    test "walks an ES module graph from the importmap, within its depth", %{tmp_dir: dir} do
      three = "https://cdn.jsdelivr.net/npm/three@0.186.1/build/three.module.js"
      core = "https://cdn.jsdelivr.net/npm/three@0.186.1/build/three.core.js"
      addons = "https://cdn.jsdelivr.net/npm/three@0.186.1/examples/jsm/"
      orbit = addons <> "controls/OrbitControls.js"
      js = "application/javascript; charset=utf-8"

      html = """
      <script type="importmap">{"imports": {"three": "#{three}", "three/addons/": "#{addons}"}}</script>
      <script type="module">
        import * as THREE from "three";
        import { OrbitControls } from "three/addons/controls/OrbitControls.js";
      </script>
      """

      # A chain l1 -> l2 -> ... from three.core.js, to show where the walk stops.
      chain =
        for i <- 1..6, into: %{} do
          {"https://cdn.jsdelivr.net/npm/three@0.186.1/build/l#{i}.js",
           ok(~s(import "./l#{i + 1}.js";), js)}
        end

      answers =
        Map.merge(chain, %{
          three =>
            ok(~s(import { a } from "./three.core.js"; export * from "./three.core.js";), js),
          core => ok(~s(import "./l1.js";), js),
          orbit => ok(~s(import { Vector3 } from "three";), js)
        })

      assert {:ok, %{resources: map, notes: []}} =
               Resources.prefetch(html, dir, fetch: fetch(answers))

      assert Map.has_key?(map, three)
      assert Map.has_key?(map, orbit)
      assert Map.has_key?(map, core)
      # three.module.js is depth 0, core 1, l1..l3 are 2..4.
      assert Map.has_key?(map, "https://cdn.jsdelivr.net/npm/three@0.186.1/build/l3.js")
      refute Map.has_key?(map, "https://cdn.jsdelivr.net/npm/three@0.186.1/build/l4.js")
      # The prefix mapping itself is a directory, not a file to fetch.
      refute Map.has_key?(map, addons)
    end

    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/module-walk-has-own-cap"
    test "the module walk has its own cap", %{tmp_dir: dir} do
      entry = "https://esm.test/app.js"
      children = for i <- 1..5, do: ~s(import "./c#{i}.js";)
      html = ~s(<script type="module" src="#{entry}"></script>)
      answers = %{entry => ok(Enum.join(children), "text/javascript")}

      assert {:ok, %{resources: map}} =
               Resources.prefetch(html, dir, fetch: fetch(answers), max_modules: 2)

      assert map_size(map) == 3
    end

    @tag subject:
           "LagrangeBrowser.Render.Resources.prefetch/3/fetches-stylesheets-fonts-one-level"
    test "fetches a stylesheet's fonts one level down and writes the map", %{tmp_dir: dir} do
      sheet = "https://fonts.googleapis.com/css2?family=Inter"
      font = "https://fonts.gstatic.com/s/inter/v1/a.woff2"
      html = ~s(<link rel="stylesheet" href="#{sheet}"><img src="https://img.test/a.png">)

      answers = %{
        sheet => ok("@font-face{src:url(#{font})}", "text/css; charset=utf-8"),
        font => ok("wOF2", "font/woff2")
      }

      assert {:ok, %{resources: map, notes: []}} =
               Resources.prefetch(html, dir, fetch: fetch(answers))

      assert Map.keys(map) |> Enum.sort() == Enum.sort([sheet, font, "https://img.test/a.png"])

      assert %{file: "resources/" <> _ = file, content_type: "font/woff2", status: 200} =
               map[font]

      assert File.read!(Path.join(dir, file)) == "wOF2"

      on_disk = dir |> Path.join("resources.json") |> File.read!() |> Jason.decode!()
      assert on_disk[font]["file"] == file

      # Asked as Chromium, so Google Fonts answers with woff2.
      assert_received {:fetched, ^sheet, opts}
      assert {"user-agent", ua} = List.keyfind(opts[:headers], "user-agent", 0)
      assert ua =~ "Chrome/"
    end

    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/cap-counts-both-levels-says"
    test "the cap counts both levels and says what it dropped", %{tmp_dir: dir} do
      images = for i <- 1..5, do: ~s(<img src="https://img.test/#{i}.png">)
      html = ~s(<link rel="stylesheet" href="https://s.test/a.css">) <> Enum.join(images)
      answers = %{"https://s.test/a.css" => ok("a{b:url(/font.woff2)}", "text/css")}

      assert {:ok, %{resources: map, notes: [note]}} =
               Resources.prefetch(html, dir, fetch: fetch(answers), max_resources: 3)

      # The stylesheet, then its font, before any image.
      assert Map.has_key?(map, "https://s.test/font.woff2")
      assert map_size(map) == 3
      assert note =~ "more than 3 external resources; 4 were not fetched"
    end

    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/refusal-http-error-notes-rest"
    test "a refusal and an HTTP error are notes, and the rest still arrives", %{tmp_dir: dir} do
      html = """
      <img src="http://169.254.169.254/latest/meta-data">
      <img src="https://img.test/gone.png">
      <img src="https://img.test/fine.png">
      """

      answers = %{
        "http://169.254.169.254/latest/meta-data" =>
          {:error,
           %{
             kind: :address_refused,
             host: "169.254.169.254",
             address: "169.254.169.254",
             class: :link_local
           }},
        "https://img.test/gone.png" => ok("nope", "text/html", 404)
      }

      assert {:ok, %{resources: map, attempted: attempted, notes: [note]}} =
               Resources.prefetch(html, dir, fetch: fetch(answers))

      assert note =~ "2 resources could not be fetched"
      assert note =~ "http://169.254.169.254/latest/meta-data (refused: link_local address)"
      assert note =~ "https://img.test/gone.png (HTTP 404)"
      refute Map.has_key?(map, "http://169.254.169.254/latest/meta-data")
      assert Map.has_key?(map, "https://img.test/fine.png")
      assert MapSet.member?(attempted, "http://169.254.169.254/latest/meta-data")
    end

    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/fetch-hangs-cut-off-at"
    test "a fetch that hangs is cut off at its timeout, not waited on", %{tmp_dir: dir} do
      html = ~s(<img src="https://slow.test/a.png"><img src="https://fast.test/b.png">)

      fetch = fn
        "https://slow.test/" <> _, _ -> receive(do: (:never_sent -> :ok))
        _url, _opts -> ok("x", "image/png")
      end

      # an hour of budget, so only the per-resource cut can end the call; a
      # prefetch that waits on the hang ends the test at its timeout
      assert {:ok, %{resources: map, attempted: attempted, notes: [note]}} =
               Resources.prefetch(html, dir,
                 fetch: fetch,
                 per_resource_ms: 200,
                 budget_ms: 3_600_000
               )

      assert MapSet.member?(attempted, "https://slow.test/a.png")
      assert Map.keys(map) == ["https://fast.test/b.png"]
      assert note =~ "https://slow.test/a.png (timed out)"
    end

    @tag subject: "LagrangeBrowser.Render.Resources.prefetch/3/nothing-starts-once-budget-spent"
    test "nothing starts once the budget is spent", %{tmp_dir: dir} do
      html = ~s(<img src="https://img.test/a.png">)

      assert {:ok, %{resources: map, notes: [note]}} =
               Resources.prefetch(html, dir, fetch: fetch(%{}), budget_ms: 0)

      assert map == %{}
      assert note =~ "the prefetch ran out of time"
      refute_received {:fetched, _, _}
    end
  end
end
