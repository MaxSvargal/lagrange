defmodule LagrangeGen.NamingTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeApp.Naming

  property "every irregular plural is the one Igniter's inflector gives" do
    check all({singular, plural} <- member_of(Map.to_list(Naming.irregular()))) do
      assert Igniter.Inflex.pluralize(singular) == plural, singular
    end
  end

  property "an irregular word keeps its plural at the end of a longer name" do
    check all(
            {singular, plural} <- member_of(Map.to_list(Naming.irregular())),
            prefix <- member_of(~w(Sales Big Team))
          ) do
      assert Naming.table(prefix <> Macro.camelize(singular)) ==
               Naming.slug(prefix) <> "_" <> plural
    end
  end

  test "the regular rule" do
    assert Naming.table("Day") == "days"
    assert Naming.table("Story") == "stories"
    assert Naming.table("Box") == "boxes"
    assert Naming.table("Church") == "churches"
    assert Naming.table("Task") == "tasks"
    assert Naming.table("Product Name") == "product_names"
  end

  test "a page path's slug" do
    assert Naming.page_slug("/") == "home"
    assert Naming.page_slug("/AboutUs") == "aboutus"
    assert Naming.page_slug("/team/new") == "team_new"
  end

  test "a name in source" do
    assert Naming.identifier("Close Deal") == {:ok, "close_deal"}
    assert Naming.identifier("rename-task") == {:ok, "rename_task"}
    assert Naming.identifier("2fa") == :error
    assert Naming.identifier("") == :error
  end

  test "the base a plan's render builds" do
    assert Naming.base("live") == :app
    assert Naming.base("plain") == :site
    assert Naming.base("controller") == :site
    assert Naming.base("static") == :blank
    assert Naming.base(Naming.render(:app)) == :app
    assert Naming.base(Naming.render(:site)) == :site
  end
end
