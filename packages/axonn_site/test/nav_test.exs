defmodule AxonnSite.NavTest do
  @moduledoc """
  The pages offered when a design is chosen come from the reference's own
  navigation (`studio/FR-048`/S2), and only from its own host
  (`studio/FR-048`/S5).

  ## Why the fixtures are whole pages and not `<nav>` fragments

  Every hazard this module exists for lives OUTSIDE the navigation: the footer
  link to the same page, the social profile, the cookie policy, the mailto. A
  fixture that contained only the menu would pass a module that returned every
  `<a>` on the page, which is the implementation this one is not.

  ## Why the host rule is a property and not only a table

  A filter can be right about every host anyone thought to write down and wrong
  about the one nobody did -- a protocol-relative link, a `mailto:`, a userinfo
  segment that makes a URL *look* on-host. The property generates the link set
  instead of enumerating it.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias AxonnSite.Nav

  doctest AxonnSite.Nav, only: [candidates: 1, path_for: 1, same_host?: 2]

  @source "https://www.beanthere.example/shop"

  defp capture(nav, extra \\ "") do
    %{
      source_url: @source,
      markup: """
      <!doctype html>
      <html>
        <head><title>Bean There</title></head>
        <body>
          <header>#{nav}</header>
          <main><a href="/deep/product-1">A product nobody asked to collect</a></main>
          <footer><a href="/legal/cookies">Cookies</a></footer>
          #{extra}
        </body>
      </html>
      """
    }
  end

  describe "a reference's navigation" do
    @tag subject: "AxonnSite.Nav.candidates/0/where-candidates-come-from-rest"
    test "is where the candidates come from, and the rest of the page is not" do
      candidates =
        capture("""
        <nav>
          <a href="/">Home</a>
          <a href="/menu">Menu</a>
          <a href="/our-story">Our story</a>
        </nav>
        """)
        |> Nav.candidates()

      assert candidates == [
               %{label: "Menu", url: "https://www.beanthere.example/menu", path: "/menu"},
               %{
                 label: "Our story",
                 url: "https://www.beanthere.example/our-story",
                 path: "/our-story"
               }
             ]

      paths = Enum.map(candidates, & &1.path)

      refute "/deep-product-1" in paths,
             """
             A product link in `<main>` is not a page of the site. Returning
             every `<a>` would offer a person a list they cannot read, at a cap
             of six they would spend on whichever links happened to come first.
             """

      refute "/legal-cookies" in paths
    end

    @tag subject: "AxonnSite.Nav.candidates/0/includes-menu-declared-role-rather"
    test "includes a menu declared by role rather than by tag" do
      assert [%{label: "Menu", path: "/menu"}] =
               capture(~s(<div role="navigation"><a href="/menu">Menu</a></div>))
               |> Nav.candidates()
    end

    @tag subject: "AxonnSite.Nav.candidates/0/excludes-root-which-design-already"
    test "🔒 excludes the root, which is the design already chosen" do
      candidates =
        capture("""
        <nav>
          <a href="/">Home</a>
          <a href="https://www.beanthere.example/">Bean There</a>
          <a href="/menu">Menu</a>
        </nav>
        """)
        |> Nav.candidates()

      assert Enum.map(candidates, & &1.path) == ["/menu"],
             """
             `/` is the chosen design. Offering it back as a page to collect
             offers a person the page they already have, at the cost of one of
             the six the bound allows.
             """
    end

    @tag subject: "AxonnSite.Nav.candidates/0/de-duplicates-path-page-would"
    test "🔒 de-duplicates by the path a page would be served at, not by URL" do
      candidates =
        capture("""
        <nav>
          <a href="/menu">Menu</a>
          <a href="/menu?from=header">Our menu</a>
          <a href="https://www.beanthere.example/menu#drinks">Drinks</a>
        </nav>
        """)
        |> Nav.candidates()

      assert Enum.map(candidates, & &1.path) == ["/menu"]

      assert [%{label: "Menu"}] = candidates,
             """
             The first wins, so the label a person reads is the first one the
             navigation gave. Three rows here would be three designer children
             writing three documents to one route.
             """
    end

    @tag subject: "AxonnSite.Nav.candidates/0/link-no-text-keeps-nil"
    test "a link with no text keeps a nil label rather than an invented one" do
      assert [%{label: nil, path: "/basket"}] =
               capture(~s(<nav><a href="/basket"><svg /></a></nav>))
               |> Nav.candidates()
    end

    @tag subject: "AxonnSite.Nav.candidates/0/collapses-whitespace-nested-label-written"
    test "collapses the whitespace a nested label is written with" do
      assert [%{label: "Our story"}] =
               capture("""
               <nav><a href="/our-story">
                 <span>Our</span>
                 <span>story</span>
               </a></nav>
               """)
               |> Nav.candidates()
    end

    @tag subject: "AxonnSite.Nav.candidates/0/resolves-relative-links-against-declared"
    test "resolves relative links against a declared <base>" do
      assert [%{url: "https://www.beanthere.example/uk/menu", path: "/uk-menu"}] =
               %{
                 source_url: @source,
                 markup: """
                 <html><head><base href="https://www.beanthere.example/uk/"></head>
                 <body><nav><a href="menu">Menu</a></nav></body></html>
                 """
               }
               |> Nav.candidates()
    end
  end

  describe "the reference's host (studio/FR-048/S5)" do
    @tag subject: "AxonnSite.Nav.candidates/0/only-host-candidate-may"
    test "🔒 is the only host a candidate may be on" do
      candidates =
        capture("""
        <nav>
          <a href="/menu">Menu</a>
          <a href="https://shop.doordash.test/beanthere">Order</a>
          <a href="https://instagram.test/beanthere">Instagram</a>
          <a href="mailto:hi@beanthere.example">Email</a>
          <a href="tel:+15550100">Call</a>
          <a href="javascript:openMenu()">Open</a>
        </nav>
        """)
        |> Nav.candidates()

      assert Enum.map(candidates, & &1.path) == ["/menu"],
             """
             An off-host link in a navigation bar is a marketplace listing, a
             payment provider or a social profile. Generating a design "from"
             one derives from a reference nobody screened.
             """
    end

    @tag subject: "AxonnSite.Nav.candidates/0/but-leading-www-not-different"
    test "but a leading www. is not a different host" do
      assert [%{path: "/menu"}] =
               capture(~s(<nav><a href="https://beanthere.example/menu">Menu</a></nav>))
               |> Nav.candidates()
    end

    @tag subject: "AxonnSite.Nav.candidates/0/host-merely-looks-like-refused"
    test "🔒 and a host that merely looks like it is refused" do
      for elsewhere <- [
            "https://beanthere.example.evil.test/menu",
            "https://www.beanthere.example.co/menu",
            "https://evil.test/?next=https://www.beanthere.example/menu"
          ] do
        assert [] =
                 capture(~s(<nav><a href="#{elsewhere}">Menu</a></nav>))
                 |> Nav.candidates(),
               "#{elsewhere} is not the reference's host and was offered as one"
      end
    end
  end

  describe "one same-host rule (design/FR-246)" do
    @reference "https://www.zzquarrymill.example/"

    for {scenario, url, expected} <- [
          {"S1: the reference's host in capitals", "https://WWW.ZZQUARRYMILL.example/menu", true},
          {"S2: a non-web scheme on the reference's host", "ftp://www.zzquarrymill.example/menu",
           false},
          {"S3: a page given as a path", "/about", true}
        ] do
      @tag subject: "AxonnSite.Nav.same_host?/2/case/#{scenario}"
      test "#{scenario}" do
        assert Nav.same_host?(unquote(url), @reference) == unquote(expected)
      end
    end

    @tag subject: "AxonnSite.Nav.same_host?/2/path-has-no-host-when"
    test "a path has no host to be on when the reference has none" do
      refute Nav.same_host?("/about", "not a url")
    end
  end

  describe "a capture with nothing to offer" do
    @tag subject: "AxonnSite.Nav.candidates/1/returns-empty-list-rather-than"
    test "🔒 returns an empty list rather than raising" do
      assert Nav.candidates(capture("")) == []
      assert Nav.candidates(%{source_url: @source, markup: "<html></html>"}) == []
      assert Nav.candidates(%{source_url: @source, markup: ""}) == []
    end

    @tag subject: "AxonnSite.Nav.candidates/1/so-does-one-no-source"
    test "🔒 and so does one with no source url, which is what a host is compared to" do
      assert Nav.candidates(%{
               source_url: nil,
               markup: ~s(<nav><a href="https://anywhere.test/menu">Menu</a></nav>)
             }) == [],
             """
             With no reference host, "same host" has no answer. Admitting every
             link would make a reference with no recorded URL the one case that
             offers a person pages from sites nobody screened.
             """

      assert Nav.candidates(%{source_url: @source, markup: nil}) == []
      assert Nav.candidates(%{}) == []
    end
  end

  describe "the path a candidate would be served at" do
    @tag subject: "AxonnSite.Nav.candidates/0/keeps-two-different-pages-different"
    test "🔒 keeps two different pages different rather than collapsing them" do
      candidates =
        capture("""
        <nav>
          <a href="/shop/coffee">Shop coffee</a>
          <a href="/wholesale/coffee">Wholesale coffee</a>
        </nav>
        """)
        |> Nav.candidates()

      assert Enum.map(candidates, & &1.path) == ["/shop-coffee", "/wholesale-coffee"],
             """
             Slugging only the LAST segment would make both of these `/coffee`,
             and de-duplication would then silently drop a page a person chose
             and paid for.
             """
    end

    @tag subject: "AxonnSite.Nav.candidates/0/truncated-truncation-still-slug"
    test "is truncated, and the truncation is still a slug" do
      long = String.duplicate("a", 200)

      assert [%{path: path}] =
               capture(~s(<nav><a href="/#{long}">Long</a></nav>))
               |> Nav.candidates()

      assert String.length(path) <= 49
      assert path =~ ~r{\A/[a-z0-9]+(-[a-z0-9]+)*\z}
    end

    @tag subject: "AxonnSite.Nav.path_for/1"
    test "decodes the escape a path is written with" do
      assert Nav.path_for("https://www.beanthere.example/our%20story") == "/our-story"
    end
  end

  # `studio/FR-048`/S5 as a property. The generator builds a navigation from
  # both hosts at once, because the defect this guards against is a filter that
  # is right about the links it was shown and wrong about the ones it was not.
  @tag subject: "AxonnSite.Nav.candidates/0/no-candidate-host-other-than"
  property "🔒 no candidate is on a host other than the reference's, and every path is a slug" do
    check all(
            ours <- list_of(segment(), min_length: 0, max_length: 4),
            theirs <- list_of(segment(), min_length: 0, max_length: 4),
            other_host <- member_of(["evil.test", "beanthere.example.evil.test", "cdn.other"])
          ) do
      links =
        Enum.map(ours, &~s(<a href="/#{&1}">#{&1}</a>)) ++
          Enum.map(theirs, &~s(<a href="https://#{other_host}/#{&1}">#{&1}</a>))

      candidates =
        capture("<nav>#{Enum.join(links)}</nav>")
        |> Nav.candidates()

      for %{url: url, path: path} <- candidates do
        assert URI.parse(url).host in ["beanthere.example", "www.beanthere.example"],
               "#{url} is not on the reference's host"

        assert path =~ ~r{\A/[a-z0-9]+(-[a-z0-9]+)*\z}, "#{path} is not a servable slug"
      end

      assert length(candidates) <= length(ours)
    end
  end

  defp segment do
    string(?a..?z, min_length: 1, max_length: 8)
  end
end
