defmodule LagrangeSite.DigestTest do
  @moduledoc """
  What the digest promises the designer.

  ⚠️ The assertions are about *content*, not about size. "Smaller" is trivially
  true of any lossy transform; the property that makes this one safe is that
  every line it emits is a literal that was in the source, and that the
  designer is told in words what was left out rather than left to notice.
  """

  use ExUnit.Case, async: true

  alias LagrangeSite.Digest

  describe "markup/1 (design/FR-192)" do
    @tag subject: "LagrangeSite.Digest.markup/1/icon-keeps-element-loses-geometry"
    test "an icon keeps its element and loses its geometry" do
      html =
        ~s(<svg class="icon" viewBox="0 0 24 24"><path d="#{String.duplicate("M12 2L4 7", 12)}"/></svg>)

      digest = Digest.markup(html)

      assert digest =~ ~s(<svg class="icon" viewBox="0 0 24 24">)
      assert digest =~ "<path"
      assert digest =~ "icon geometry omitted"
      refute digest =~ "M12 2L4 7M12"
    end

    @tag subject: "LagrangeSite.Digest.markup/1/short-path-attribute-left-alone"
    test "a short path attribute is left alone -- it costs nothing and may be shape, not icon" do
      html = ~s(<path d="M0 0h4v4z"/>)

      assert Digest.markup(html) == html
    end

    @tag subject: "LagrangeSite.Digest.markup/1/inline-script-bodies-go-say"
    test "inline script bodies go, and say where their behaviour went" do
      html = ~s(<div>copy</div><script>window.x = 1;</script>)

      digest = Digest.markup(html)

      refute digest =~ "window.x"
      assert digest =~ "<div>copy</div>"
      assert digest =~ "what it establishes is in the inventory"
    end

    @tag subject: "LagrangeSite.Digest.markup/1/structure-classes-copy-survive-untouched"
    test "structure, classes and copy survive untouched" do
      html = ~s(<section class="hero"><h1 class="title">Ship faster</h1></section>)

      assert Digest.markup(html) == html
    end
  end

  describe "styles/1 (design/FR-192)" do
    @tag subject: "LagrangeSite.Digest.styles/1/stylesheet-small-enough-read-handed"
    test "a stylesheet small enough to read is handed over untouched" do
      sheet = ":root { --brand: #0af; }\n.card { border-radius: 12px; }"

      assert Digest.styles([sheet]) == sheet
    end

    @tag subject: "LagrangeSite.Digest.styles/1/vendor-sized-bundle-becomes-tokens"
    test "a vendor-sized bundle becomes the tokens, colours and breakpoints inside it" do
      bulk = String.duplicate("/* padding to push past the verbatim limit */\n", 900)

      sheet = """
      :root { --brand-500: #0af; --radius-lg: 12px; }
      #{bulk}
      body { font-family: "Inter", system-ui; }
      @media (min-width: 768px) { .grid { gap: 24px; } }
      .card { border-radius: 12px; transition: opacity 200ms ease-out; }
      """

      digest = Digest.styles([sheet])

      refute digest =~ "padding to push past"
      assert digest =~ "--brand-500: #0af"
      assert digest =~ "--radius-lg: 12px"
      assert digest =~ "#0af"
      assert digest =~ "Inter"
      assert digest =~ "(min-width: 768px)"
      assert digest =~ "12px"
      assert digest =~ "opacity 200ms ease-out"

      # ⚠️ Stated, not implied. A designer that cannot tell a short sheet from
      # a summarised one will reproduce the summary.
      assert digest =~ "too much to read"
    end

    @tag subject: "LagrangeSite.Digest.styles/1/no-stylesheets-says-so-rather"
    test "no stylesheets says so rather than saying nothing" do
      assert Digest.styles(nil) == "(none carried)"
      assert Digest.styles([]) == "(none carried)"
      assert Digest.styles(["   "]) == "(none carried)"
    end
  end
end
