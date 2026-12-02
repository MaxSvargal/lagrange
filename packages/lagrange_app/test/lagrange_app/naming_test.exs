defmodule LagrangeApp.NamingTest do
  use ExUnit.Case, async: true

  alias LagrangeApp.Naming

  @apps [
    {:my_app, "MyApp"},
    {"my_app", "MyApp"},
    {:shop2, "Shop2"},
    {"shop2", "Shop2"},
    {:a_b_c, "ABC"},
    {"a_b_c", "ABC"}
  ]

  for {app, prefix} <- @apps do
    test "names/1 of #{inspect(app)}" do
      prefix = unquote(prefix)
      names = Naming.names(unquote(app))

      assert names.prefix == prefix
      assert names.web == Module.concat([prefix <> "Web"])
      assert names.domain == Module.concat([prefix, "Content"])
      assert names.repo == Module.concat([prefix, "Repo"])
      assert names.accounts == Module.concat([prefix, "Accounts"])
    end

    test "domain/1 and module/2 of #{inspect(app)}" do
      prefix = unquote(prefix)

      assert Naming.domain(unquote(app)) == prefix <> ".Content"
      assert Naming.module(unquote(app), "line_item") == prefix <> ".Content.LineItem"
      assert Naming.module(unquote(app), :Person) == prefix <> ".Content.Person"
    end
  end

  test "names/1 of my_app spells the modules a generated app holds" do
    assert Naming.names(:my_app).web == MyAppWeb
    assert Naming.names(:my_app).domain == MyApp.Content
    assert Naming.names(:my_app).repo == MyApp.Repo
    assert Naming.names(:my_app).accounts == MyApp.Accounts
    assert Naming.names(:my_app).prefix == "MyApp"
  end
end
