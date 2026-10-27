defmodule LagrangeGen.RecipesTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Plan
  alias LagrangeGen.Recipes
  alias LagrangeGen.Traits

  @items Enum.map(
           Path.wildcard(Path.expand("../../lib/lagrange_gen/items/*", __DIR__)) ++
             Path.wildcard(Path.expand("../../../lagrange_ai/priv/items/*", __DIR__)),
           &Path.basename/1
         )

  describe "design/FR-377: the kit builds whole domains from recipes" do
    test "the recipes are crm, ats, helpdesk, booking, ai_chat and ai_bot" do
      assert Recipes.ids() == ~w(ai_bot ai_chat ats booking crm helpdesk)
    end

    for id <- ~w(ai_bot ai_chat ats booking crm helpdesk) do
      test "#{id} names only traits, types, items and entities the kit has" do
        assert Recipes.problems(unquote(id), @items) == []
      end

      test "#{id} builds, and every module it writes parses" do
        files = Plan.render(Recipes.plan(unquote(id)), app: "studio")

        for {path, source} <- files, Path.extname(path) in ~w(.ex .exs) do
          assert {:ok, _ast} = Code.string_to_quoted(source), "#{path} does not parse"
        end
      end
    end

    test "the CRM's deals move through stages, keep notes and are assigned" do
      plan = Traits.expand(Recipes.plan("crm"))
      names = Enum.map(plan.entities, & &1["name"])

      assert ~w(Company Contact Deal DealStageChange DealNote) -- names == []
      deal = Enum.find(plan.entities, &(&1["name"] == "Deal"))
      assert Enum.sort(Map.keys(Traits.of(deal))) == ~w(assignee notes stages)
    end

    test "the brief's lines name each recipe with its entities' traits" do
      lines = Recipes.lines()
      assert length(lines) == 6
      assert Enum.find(lines, &(&1 =~ "`crm`")) =~ "Deal (assignee, notes, stages)"
      assert Enum.find(lines, &(&1 =~ "`ats`")) =~ "Candidate (assignee, files, notes, stages)"
    end

    test "a brief's chosen recipe brings the items of it the catalog holds (S1)" do
      assert Recipes.chosen("crm", ~w(accounts contact)) == {"crm", ["accounts"]}
      assert Recipes.chosen("spaceship", ~w(accounts)) == nil
      assert Recipes.chosen(nil, []) == nil
    end

    test "a recipe naming what the kit lacks is reported, and an unknown id has no plan" do
      assert {:item, "accounts"} in Recipes.problems("crm", [])
      assert Recipes.plan("nope") == nil
      assert Recipes.fetch(nil) == :error
    end
  end
end
