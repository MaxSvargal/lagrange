defmodule Lagrange.Operators.Changes.SpendEnrollmentToken do
  @moduledoc """
  Revokes `:enroll`'s token in the action's transaction.
  The revocation is conditional (`single_use?`), so of two enrollments racing
  on one link exactly one commits.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias AshAuthentication.TokenResource
  alias Lagrange.Operators.Token

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, operator ->
      token = Ash.Changeset.get_argument(changeset, :token)

      case TokenResource.Actions.revoke(Token, token, single_use?: true, authorize?: false) do
        :ok -> {:ok, operator}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
