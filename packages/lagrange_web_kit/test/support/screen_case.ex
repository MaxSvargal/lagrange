defmodule LagrangeWeb.Test.ScreenCase do
  @moduledoc "Signs a person in and seeds the units and items the screen tests draw."
  use Boundary, top_level?: true, check: [in: false, out: false]

  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Test.Catalog

  def person do
    {user, _password} = Generators.Accounts.user()
    Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})
  end

  def signed_in(user) do
    Phoenix.ConnTest.build_conn()
    |> Plug.Test.init_test_session(%{})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end

  def unit(title, hidden? \\ false),
    do: Ash.Seed.seed!(Catalog.Unit, %{title: title, hidden: hidden?})

  def item(owner, attrs \\ %{}) do
    Ash.Seed.seed!(Catalog.Item, Map.merge(%{name: "Bolt", owner_id: owner.id}, attrs))
  end
end
