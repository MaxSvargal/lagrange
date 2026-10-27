defmodule Lagrange.Accounts.Invitation.Summary do
  @moduledoc """
  What an invitation tells its recipient: the organization and who invited
  (`accounts/FR-023`). Shared by the mail and the page that accepts it.
  """
  @moduledoc tier: :internal
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.User
  alias Lagrange.Tenancy.Tenant

  @type t :: %{organization: String.t(), inviter: String.t() | nil}

  @doc false
  @spec describe(Invitation.t()) :: t()
  def describe(%Invitation{} = invitation) do
    %{
      organization: organization_name(invitation.tenant_id),
      inviter: inviter(invitation.invited_by_id)
    }
  end

  # `authorize?: false`: an organization's name is a platform fact, and the
  # recipient may have no account to authorize against.
  defp organization_name(tenant_id) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      {:ok, %Tenant{name: name}} -> name
      _unavailable -> "an organization on #{Lagrange.Product.Declaration.identity().name}"
    end
  end

  defp inviter(nil), do: nil

  defp inviter(user_id) do
    case Ash.get(User, user_id, authorize?: false) do
      {:ok, %User{email: email}} -> to_string(email)
      _unavailable -> nil
    end
  end
end
