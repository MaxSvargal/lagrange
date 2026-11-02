defmodule LagrangeGen.Accounts.OwnerSources do
  @moduledoc """
  The owner's accounts page's link and routes. The page itself is a plain template.
  """

  @doc "The page's link on the owner area's index."
  def link, do: ~s(    <li><a href="/owner/accounts">Accounts</a></li>\n)

  @doc "The page's routes, inside the owner scope."
  def routes do
    ~s(    get "/accounts", OwnerAccountsController, :index\n) <>
      ~s(    post "/accounts/:id/password", OwnerAccountsController, :password\n)
  end
end
