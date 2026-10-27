defmodule LagrangeFonts.FontFacesTest do
  @moduledoc """
  The `@font-face` reader over the shapes real stylesheets use.

  Fault injection: read `local()` like `url()`. "local() is skipped, and the
  url() after it kept" fails, because the local name resolves into a URL.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a sheet's @font-face rules read into family, weight, style and sources

  alias LagrangeFonts.FontFaces

  @sheet "https://roasters.example/css/site.css"

  defp urls(css, base \\ @sheet) do
    css |> FontFaces.read(base) |> Enum.flat_map(& &1.sources) |> Enum.map(& &1.url)
  end

  describe "families" do
    for {label, declared} <- [
          {"double-quoted", ~s|"Roastery Serif"|},
          {"single-quoted", ~s|'Roastery Serif'|},
          {"unquoted, with the spaces CSS collapses", "Roastery   Serif"}
        ] do
      @tag subject: "LagrangeFonts.FontFaces.read/2/case/#{label}"
      test label do
        css = "@font-face{font-family:#{unquote(declared)};src:url(r.woff2)}"
        assert [%{family: "Roastery Serif"}] = FontFaces.read(css, @sheet)
      end
    end

    @tag subject: "LagrangeFonts.FontFaces.read/2/rule-without-font-family-dropped"
    test "a rule without font-family is dropped" do
      assert FontFaces.read("@font-face{src:url(r.woff2)}", @sheet) == []
    end
  end

  describe "weight and style" do
    for {declared, weight, style} <- [
          {"", "400", "normal"},
          {"font-weight:bold;font-style:italic;", "700", "italic"},
          {"font-weight:normal;font-style:normal;", "400", "normal"},
          {"font-weight:300;font-style:oblique 10deg;", "300", "italic"},
          {"font-weight:100 900;", "100 900", "normal"}
        ] do
      @tag subject:
             "LagrangeFonts.FontFaces.read/2/declared-weight-and-style/#{inspect(declared)}/#{weight}/#{style}"
      test "#{inspect(declared)} is #{weight} #{style}" do
        css = "@font-face{font-family:R;#{unquote(declared)}src:url(r.woff2)}"

        assert [%{weight: unquote(weight), style: unquote(style)}] =
                 FontFaces.read(css, @sheet)
      end
    end
  end

  describe "src lists" do
    @tag subject: "LagrangeFonts.FontFaces.read/2/comma-separated-list-keeps-every"
    test "a comma-separated list keeps every url() in order, with its format() hint" do
      css = """
      @font-face {
        font-family: "Roastery Serif";
        src: url("../fonts/r.woff2") format("woff2"),
             url('../fonts/r.woff') format('woff'),
             url(../fonts/r.ttf) format(truetype);
      }
      """

      assert [%{sources: sources}] = FontFaces.read(css, @sheet)

      assert sources == [
               %{url: "https://roasters.example/fonts/r.woff2", format: "woff2"},
               %{url: "https://roasters.example/fonts/r.woff", format: "woff"},
               %{url: "https://roasters.example/fonts/r.ttf", format: "truetype"}
             ]
    end

    @tag subject: "LagrangeFonts.FontFaces.read/2/no-format-nil-list-hints"
    test "no format() is nil, and a list of hints keeps the first" do
      css = ~s|@font-face{font-family:R;src:url(a.woff2),url(b.woff2) format("woff2", "woff")}|

      assert [%{sources: [%{format: nil}, %{format: "woff2"}]}] = FontFaces.read(css, @sheet)
    end

    @tag subject: "LagrangeFonts.FontFaces.read/2/tech-read-past-variations-still"
    test "tech() is read past, and -variations is still the format it names" do
      css =
        ~s|@font-face{font-family:R;src:url(v.woff2) format("woff2-variations") tech(variations)}|

      assert [%{sources: [%{url: "https://roasters.example/css/v.woff2", format: "woff2"}]}] =
               FontFaces.read(css, @sheet)
    end

    @tag subject: "LagrangeFonts.FontFaces/local-skipped-url-after-kept"
    test "local() is skipped, and the url() after it kept" do
      css = ~s|@font-face{font-family:R;src:local("Roastery Serif"),local(Roastery),url(r.woff)}|

      assert urls(css) == ["https://roasters.example/css/r.woff"]
    end

    @tag subject: "LagrangeFonts.FontFaces/data-sources-skipped"
    test "data: sources are skipped" do
      css =
        ~s|@font-face{font-family:R;src:url("data:font/woff2;base64,d09GMgAB") format("woff2"),url(r.woff)}|

      assert urls(css) == ["https://roasters.example/css/r.woff"]
    end

    @tag subject: "LagrangeFonts.FontFaces.read/2/rule-left-no-source-dropped"
    test "a rule left with no source is dropped" do
      assert FontFaces.read(~s|@font-face{font-family:R;src:local("R")}|, @sheet) == []
    end

    @tag subject: "LagrangeFonts.FontFaces/or-inside-quoted-url-does"
    test "a ; or , inside a quoted url does not cut the entry" do
      css = ~s|@font-face{font-family:R;src:url("r;1,2.woff2") format("woff2")}|
      assert urls(css) == ["https://roasters.example/css/r;1,2.woff2"]
    end
  end

  describe "resolution" do
    @tag subject: "LagrangeFonts.FontFaces/climbs-from-sheets-own-directory"
    test "../ climbs from the sheet's own directory, not the page's" do
      css = "@font-face{font-family:R;src:url(../../fonts/r.woff2)}"

      assert urls(css, "https://roasters.example/assets/css/site.css") == [
               "https://roasters.example/fonts/r.woff2"
             ]
    end

    @tag subject: "LagrangeFonts.FontFaces/root-relative-protocol-relative-absolute"
    test "root-relative, protocol-relative and absolute URLs" do
      css =
        "@font-face{font-family:R;src:url(/f/a.woff2),url(//cdn.example/b.woff2),url(https://x.example/c.woff2)}"

      assert urls(css) == [
               "https://roasters.example/f/a.woff2",
               "https://cdn.example/b.woff2",
               "https://x.example/c.woff2"
             ]
    end

    @tag subject: "LagrangeFonts.FontFaces/source-does-not-resolve-http"
    test "a source that does not resolve to http(s) is dropped" do
      css =
        "@font-face{font-family:R;src:url(javascript:alert(1)),url(ftp://x.example/a.woff),url(ok.woff)}"

      assert urls(css) == ["https://roasters.example/css/ok.woff"]
    end
  end

  describe "the rest of the sheet" do
    @tag subject: "LagrangeFonts.FontFaces.read/2/several-rules-come-back-sheets"
    test "several rules come back in the sheet's order, and other rules are ignored" do
      css = """
      body { font-family: "Roastery Serif", serif; }
      /* @font-face{font-family:Commented;src:url(no.woff2)} */
      @font-face { font-family: "Roastery Serif"; font-weight: 400; src: url(r-400.woff2); }
      @media (min-width: 40em) { h1 { font-weight: 700 } }
      @FONT-FACE { font-family: "Roastery Serif"; font-weight: 700; src: url(r-700.woff2); }
      """

      assert [%{weight: "400"}, %{weight: "700"}] = FontFaces.read(css, @sheet)
      refute "https://roasters.example/css/no.woff2" in urls(css)
    end

    @tag subject: "LagrangeFonts.FontFaces.read/2/css-no-font-face-value"
    test "CSS with no @font-face, and a value that is not CSS, read as none" do
      assert FontFaces.read(".a{color:red}", @sheet) == []
      assert FontFaces.read(nil, @sheet) == []
    end
  end
end
