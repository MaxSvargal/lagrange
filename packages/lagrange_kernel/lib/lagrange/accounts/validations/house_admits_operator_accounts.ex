defmodule Lagrange.Accounts.Validations.HouseAdmitsOperatorAccounts do
  @moduledoc """
  The house tenant admits operators' studio accounts and nobody else.

    * On `Membership :grant`, the user granted must be a studio account.
    * On `Invitation :invite` and `EmailDomainClaim :claim`, a house tenant
      is refused outright: nobody joins it by invitation or by domain.

  Runs whatever the actor and with authorization off, so no path into the
  house tenant skips it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  require Ash.Query

  @impl true
  def validate(changeset, opts, _context) do
    tenant_id = Ash.Changeset.get_attribute(changeset, :tenant_id)

    cond do
      is_nil(tenant_id) ->
        :ok

      not house?(tenant_id) ->
        :ok

      Keyword.get(opts, :admit, :nobody) == :operator_accounts and operator_account?(changeset) ->
        :ok

      true ->
        {:error, field: :tenant_id, message: "does not admit this account"}
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp house?(tenant_id) do
    case Lagrange.Tenancy.get_tenant(tenant_id,
           authorize?: false,
           query: [select: [:id, :house?]]
         ) do
      {:ok, %{house?: true}} -> true
      _other -> false
    end
  end

  defp operator_account?(changeset) do
    case Ash.Changeset.get_attribute(changeset, :user_id) do
      nil ->
        false

      user_id ->
        Lagrange.Accounts.User
        |> Ash.Query.filter(id == ^user_id and not is_nil(operator_id))
        |> Ash.exists?(authorize?: false)
    end
  end
end
