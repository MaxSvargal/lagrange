defmodule LagrangeFonts.FontsTest do
  @moduledoc """
  The reference's own family where it is openly licensed, and a named substitute
  where it is not.

  ## Why the substitute is asserted by name

  D6 rejects "choose something close" precisely because it is an instruction:
  two runs against the same reference would answer differently and neither
  answer would be wrong enough to notice. So the assertions name the face, which
  is what makes the table a decision rather than a tendency.
  """
  use ExUnit.Case, async: true

  alias LagrangeFonts.Fonts

  alias LagrangeFonts.FontCatalog

  defp chosen(stylesheets, opts \\ []) do
    {:ok, choices} = Fonts.choose(stylesheets, opts)
    choices
  end

  defp families(stylesheets), do: stylesheets |> chosen() |> Enum.map(& &1.family)

  # A catalog built from names, as the generated one is keyed.
  defp catalog(names), do: Map.new(names, &{FontCatalog.id(&1), &1})

  describe "a face the built application can host is preferred (design/FR-017)" do
    @tag subject: "LagrangeFonts.Fonts/open-family-catalog-does-not"
    test "🔒 an open family the catalog does not package is substituted, and the record says so" do
      # Lora is open by licence; this catalog does not package it, so the
      # stack's class default (serif) stands in.
      css = ~s(body { font-family: "Lora", serif; })

      assert [
               %{
                 requested: "Lora",
                 family: "Source Serif 4",
                 origin: :substitute,
                 requested_obtainable: false
               }
             ] = chosen([css], catalog: catalog(["Source Serif 4"]))
    end

    @tag subject: "LagrangeFonts.Fonts/hostable-open-family-used-recorded"
    test "🔒 a hostable open family is used and recorded as obtainable" do
      assert [%{family: "Inter", origin: :reference, requested_obtainable: true}] =
               chosen([~s(body { font-family: Inter, sans-serif; })])
    end

    @tag subject: "LagrangeFonts.Fonts.choose/1/answer-comes-from-embedded-catalog"
    test "🔒 the answer comes from the embedded catalog, identically, with no network" do
      css =
        ~s(body { font-family: "Playfair Display", serif; } p { font-family: Futura, sans-serif; })

      assert Fonts.choose([css]) == Fonts.choose([css], catalog: FontCatalog.families())
      assert {:ok, [_ | _]} = Fonts.choose([css])
    end

    @tag subject: "LagrangeFonts.Fonts.fallback_family/0/every-face-tables-can-hand"
    test "every face the tables can hand back is in the committed catalog" do
      for family <- [
            "Inter",
            "Jost",
            "Lora",
            "JetBrains Mono",
            "Montserrat",
            Fonts.fallback_family()
          ] do
        assert FontCatalog.hostable?(family), "#{family} is not in the hostable catalog"
      end
    end
  end

  describe "an openly licensed family" do
    @tag subject: "LagrangeFonts.Fonts/carried-over-itself"
    test "is carried over as itself" do
      css = ~s(body { font-family: "Inter", sans-serif; })

      assert [%{requested: "Inter", family: "Inter", origin: :reference}] = chosen([css])
    end

    @tag subject: "LagrangeFonts.Fonts.open?/1"
    test "however the reference happened to case or quote it" do
      assert [%{origin: :reference}] = chosen([~s(h1 { font-family: 'Playfair Display'; })])
      assert Fonts.open?("playfair display")
      assert Fonts.open?("IBM Plex Mono")
    end
  end

  describe "a family that is not" do
    @tag subject: "LagrangeFonts.Fonts/substituted-from-table-name"
    test "🔒 is substituted from the table, by name" do
      css = ~s(body { font-family: "Helvetica Neue", Arial, sans-serif; })

      assert [%{requested: "Helvetica Neue", family: "Inter", origin: :substitute}] =
               chosen([css])
    end

    @tag subject: "LagrangeFonts.Fonts/each-proprietary-face-has-own"
    test "and each proprietary face has its own answer rather than one blanket one" do
      assert families([~s(a { font-family: Futura, sans-serif; })]) == ["Jost"]
      assert families([~s(a { font-family: Georgia, serif; })]) == ["Lora"]
      assert families([~s(a { font-family: Consolas, monospace; })]) == ["JetBrains Mono"]
      assert families([~s(a { font-family: "Proxima Nova", sans-serif; })]) == ["Montserrat"]
    end

    @tag subject: "LagrangeFonts.Fonts/family-nothing-knows-falls-own"
    test "a family nothing knows falls to its own stack's generic keyword" do
      assert families([~s(a { font-family: "Studio Grotesque Trial", serif; })]) ==
               ["Source Serif 4"]

      assert families([~s(a { font-family: "Studio Grotesque Trial", monospace; })]) ==
               ["JetBrains Mono"]
    end

    @tag subject: "LagrangeFonts.Fonts.fallback_family/0/one-no-generic-keyword-at"
    test "and one with no generic keyword at all falls to the named fallback" do
      assert families([~s(a { font-family: "Studio Grotesque Trial"; })]) ==
               [Fonts.fallback_family()]
    end
  end

  describe "which families are chosen" do
    @tag subject: "LagrangeFonts.Fonts/most-declared-first-because-one"
    test "the most-declared first, because that is the one the page is set in" do
      css = """
      body { font-family: Georgia, serif; }
      p { font-family: Georgia, serif; }
      li { font-family: Georgia, serif; }
      code { font-family: Consolas, monospace; }
      """

      assert families([css]) == ["Lora", "JetBrains Mono"]
    end

    @tag subject: "LagrangeFonts.Fonts/at-most-three-because-cascade"
    test "at most three, because a cascade is not a set of typefaces" do
      css =
        Enum.map_join(1..8, "\n", fn n ->
          ~s(.s#{n} { font-family: "Face #{n}", sans-serif; })
        end)

      assert length(chosen([css])) <= 3
    end

    @tag subject: "LagrangeFonts.Fonts/deduplicated-face-actually-chosen-not"
    test "deduplicated on the face actually chosen, not on what was asked for" do
      css = ~s(h1 { font-family: Helvetica; } h2 { font-family: Arial; })

      assert families([css]) == ["Inter"]
    end

    @tag subject: "LagrangeFonts.Fonts/read-across-every-captured-stylesheet"
    test "read across every captured stylesheet, not only the first" do
      assert families([~s(a { font-family: Futura, sans-serif; })]) == ["Jost"]

      assert families([
               ~s(a { font-family: Futura, sans-serif; }),
               ~s(b { font-family: Georgia, serif; })
             ]) == ["Jost", "Lora"]
    end
  end

  describe "a reference that declared nothing readable" do
    @tag subject: "LagrangeFonts.Fonts.fallback_family/0/still-yields-face-because-design"
    test "🔒 still yields a face, because a design has to be set in something" do
      assert [%{family: family, origin: :substitute}] = chosen([])
      assert family == Fonts.fallback_family()

      assert chosen([~s(body { color: red; })]) == chosen([]),
             """
             "None" is not a value the designer can act on -- it becomes a
             document set in whatever the browser defaults to, which is the one
             thing the reference certainly was not set in.
             """
    end

    @tag subject: "LagrangeFonts.Fonts.fallback_family/0/stack-nothing-but-generic-keywords"
    test "and a stack of nothing but generic keywords is not a family" do
      assert families([~s(body { font-family: sans-serif; })]) == [Fonts.fallback_family()]
    end
  end
end
