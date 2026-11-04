defmodule Lagrange.Accounts.User.Changes.JudgePassword do
  @moduledoc """
  Asks the product's authority to judge a new password for each
  organization the person belongs to (`accounts/FR-061`). The first
  refusal is an error on the password field, so nothing is written. It sits
  on `:change_password` and `:reset_password_with_token`; a registration
  belongs to no organization yet, so none judges it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.Authority

  @impl true
  def change(changeset, _opts, _context) do
    password = Ash.Changeset.get_argument(changeset, :password)

    case refusal(password, organizations(changeset)) do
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

  defp refusal(password, organizations) when is_binary(password) do
    Enum.find_value(organizations, fn organization ->
      case Authority.judge_password(password, organization) do
        :ok -> nil
        {:error, message} -> {:refused, message}
      end
    end)
  end

  defp refusal(_password, _organizations), do: nil

  defp organizations(%{data: %{id: user_id}}) when is_binary(user_id) do
    case Lagrange.Accounts.memberships_for_user(user_id, authorize?: false) do
      {:ok, memberships} -> Enum.map(memberships, & &1.tenant_id)
      {:error, _reason} -> []
    end
  end

  defp organizations(_changeset), do: []
end
