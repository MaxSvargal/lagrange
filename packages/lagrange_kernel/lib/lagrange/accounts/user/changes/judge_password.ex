defmodule Lagrange.Accounts.User.Changes.JudgePassword do
  @moduledoc """
  Asks the product's authority to judge a new password for each
  organization the person belongs to (`accounts/FR-061`, `FR-069`). The first
  refusal is an error on the password field, so nothing is written. It sits
  on `:change_password`, `:reset_password_with_token` and
  `:register_with_password`. A registration is judged only by the
  organization of the invitation it names, when that invitation is pending
  for the same address (`accounts/FR-071`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.Authority

  @impl true
  def change(changeset, _opts, _context) do
    password = Ash.Changeset.get_argument(changeset, :password)

    case refusal(person(changeset), password, organizations(changeset)) do
      nil ->
        changeset

      {:refused, message} ->
        Ash.Changeset.add_error(changeset,
          field: :password,
          message: message || "is not accepted"
        )
    end
  end

  # The judgement reads only the argument and the person's memberships, so
  # an atomic update runs it unchanged.
  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp refusal(person, password, organizations) when is_binary(password) do
    Enum.find_value(organizations, fn organization ->
      case Authority.judge_password(person, password, organization) do
        :ok -> nil
        {:error, message} -> {:refused, message}
      end
    end)
  end

  defp refusal(_person, _password, _organizations), do: nil

  defp person(%{action_type: :create}), do: nil
  defp person(%{data: person}), do: person

  defp organizations(%{action_type: :create} = changeset) do
    with id when is_binary(id) <- Ash.Changeset.get_argument(changeset, :invitation_id),
         email when not is_nil(email) <- Ash.Changeset.get_argument(changeset, :email),
         {:ok, invitations} <- Lagrange.Accounts.pending_invitations_for(email, authorize?: false) do
      for %{id: ^id, tenant_id: tenant_id} <- invitations, do: tenant_id
    else
      _none -> []
    end
  end

  defp organizations(%{data: %{id: user_id} = person}) when is_binary(user_id) do
    case Lagrange.Accounts.memberships_for_user(user_id, actor: person) do
      {:ok, memberships} -> Enum.map(memberships, & &1.tenant_id)
      {:error, _reason} -> []
    end
  end

  defp organizations(_changeset), do: []
end
