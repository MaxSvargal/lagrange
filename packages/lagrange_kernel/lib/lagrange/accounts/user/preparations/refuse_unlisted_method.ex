defmodule Lagrange.Accounts.User.Preparations.RefuseUnlistedMethod do
  @moduledoc """
  Refuses a sign-in read whose method the product does not list
  (`accounts/FR-059`), with the strategy's ordinary authentication failure.

      prepare({RefuseUnlistedMethod, method: :passkey})
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  @impl true
  def prepare(query, opts, _context) do
    method = Keyword.fetch!(opts, :method)

    if Lagrange.Accounts.SignIn.method?(method) do
      query
    else
      Ash.Query.add_error(
        query,
        AshAuthentication.Errors.AuthenticationFailed.exception(
          query: query,
          caused_by: %{module: __MODULE__, method: method, message: "the sign-in method is off"}
        )
      )
    end
  end
end
