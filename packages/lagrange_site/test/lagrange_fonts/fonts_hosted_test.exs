defmodule LagrangeFonts.FontsHostedTest do
  @moduledoc """
  `Fonts.choose/2`'s `hosted:` input and the `:hosted` origin (`design/FR-194`,
  D5).

  The oracle is a property: over random family lists, with a hosting record
  claimed for every one of them, a family the package catalog carries is never
  `:hosted`, and is never a hosting candidate. The catalog is first because a
  package needs no kept file and installs every weight.

  Fault injection: move `:hosted` ahead of `:catalog` in `Fonts`' `@order`. The
  property fails on its first catalog family, and so does
  `design/FR-194`/S5, because `hosting_candidates/2` reads the same list and
  the capture then fetches Inter's face.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeFonts.FontCatalog
  alias LagrangeFonts.Fonts

  # Open and packaged, so the catalog answers them.
  @catalog_families ["Inter", "Roboto", "Lato", "Montserrat", "Playfair Display"]
  # Neither packaged nor open: one the substitute table names, and two it does
  # not.
  @own_families ["Roastery Serif", "Helvetica", "Acme Grotesk"]

  defp record(family, opts \\ []) do
    %{
      "requested" => family,
      "origin" => Keyword.get(opts, :origin, "hosted"),
      "licence" => "OFL-1.1",
      "faces" => [
        %{
          "asset_id" => "asset-#{family}",
          "filename" => "f-400-normal.woff2",
          "weight" => "400",
          "style" => "normal",
          "format" => "woff2",
          "copyright" => "Copyright #{family}"
        }
      ]
    }
  end

  defp css(families) do
    families
    |> Enum.with_index()
    |> Enum.map_join(fn {family, index} -> ~s|.c#{index}{font-family:"#{family}",serif}| end)
  end

  defp on_catalog?(family), do: Fonts.open?(family) and FontCatalog.hostable?(family)

  @tag subject: "LagrangeFonts.Fonts.choose/2/family-catalog-never-hosted-whatever"
  property "a family on the catalog is never :hosted, whatever hosted: says" do
    check all(
            families <-
              StreamData.member_of(@catalog_families ++ @own_families)
              |> StreamData.list_of(min_length: 1, max_length: 3)
              |> StreamData.map(&Enum.uniq/1)
          ) do
      stylesheets = [css(families)]

      assert {:ok, choices} = Fonts.choose(stylesheets, hosted: Enum.map(families, &record/1))

      for choice <- choices, on_catalog?(choice.requested) do
        assert choice.origin == :reference, "#{choice.requested} was #{choice.origin}"
      end

      for choice <- choices, not on_catalog?(choice.requested) do
        assert choice.origin == :hosted
        assert is_binary(choice.substitute) and choice.substitute != choice.requested
      end

      refute Enum.any?(Fonts.hosting_candidates(stylesheets), &on_catalog?/1)
    end
  end

  describe "a hosted choice" do
    @tag subject: "LagrangeFonts.Fonts.choose/2/comes-ahead-substitute-table-records"
    test "comes ahead of the substitute table, and records what the table would have given" do
      assert {:ok, [choice]} =
               Fonts.choose([css(["Helvetica"])], hosted: [record("Helvetica")])

      assert %{family: "Helvetica", origin: :hosted, licence: "OFL-1.1", substitute: "Inter"} =
               choice

      assert [%{asset_id: "asset-Helvetica", weight: "400", copyright: "Copyright Helvetica"}] =
               choice.faces
    end

    @tag subject: "LagrangeFonts.Fonts.choose/2/reads-atom-keyed-record-same"
    test "reads an atom-keyed record the same as one read back off the row" do
      atoms = %{
        requested: "Roastery Serif",
        origin: :hosted,
        licence: "Apache-2.0",
        faces: [
          %{
            asset_id: "a",
            filename: "r.woff",
            weight: "700",
            style: "italic",
            format: "woff",
            copyright: nil
          }
        ]
      }

      assert {:ok, [%{origin: :hosted, licence: "Apache-2.0", faces: [%{asset_id: "a"}]}]} =
               Fonts.choose([css(["Roastery Serif"])], hosted: [atoms])
    end

    @tag subject: "LagrangeFonts.Fonts.choose/2/record-no-faces-not-hosted"
    test "a record with no faces is not a hosted family" do
      empty = Map.put(record("Roastery Serif"), "faces", [])

      assert {:ok, [%{origin: :substitute, family: "Source Serif 4"}]} =
               Fonts.choose([css(["Roastery Serif"])], hosted: [empty])
    end
  end

  describe "a family tried and not hosted" do
    @tag subject: "LagrangeFonts.Fonts.choose/2/resolves-before-keeps-reason-beside"
    test "resolves as before, and keeps the reason beside the choice" do
      tried = %{"requested" => "Roastery Serif", "not_hosted" => "licence_unstated"}

      assert {:ok, [choice]} = Fonts.choose([css(["Roastery Serif"])], hosted: [tried])

      assert choice == %{
               requested: "Roastery Serif",
               family: "Source Serif 4",
               origin: :substitute,
               requested_obtainable: false,
               not_hosted: "licence_unstated"
             }
    end

    @tag subject: "LagrangeFonts.Fonts.choose/1/recorded-substitute-or-reference-choice"
    test "a recorded substitute or reference choice fed back changes nothing" do
      stylesheets = [css(["Roastery Serif", "Inter"])]
      {:ok, first} = Fonts.choose(stylesheets)

      recorded =
        Enum.map(first, fn choice -> Map.new(choice, fn {k, v} -> {to_string(k), v} end) end)

      assert Fonts.choose(stylesheets, hosted: recorded) == {:ok, first}
    end
  end

  describe "hosting candidates" do
    @tag subject: "LagrangeFonts.Fonts.hosting_candidates/1"
    test "are the requested families the catalog does not answer, most-declared first" do
      stylesheets = [css(["Acme Grotesk", "Inter", "Acme Grotesk", "Helvetica"])]

      assert Fonts.hosting_candidates(stylesheets) == ["Acme Grotesk", "Helvetica"]
    end

    @tag subject: "LagrangeFonts.Fonts.hosting_candidates/2"
    test "take :catalog as choose/2 does" do
      assert Fonts.hosting_candidates([css(["Inter"])], catalog: %{}) == ["Inter"]
    end
  end
end
