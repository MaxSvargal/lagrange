defmodule Lagrange.Accounts.PlatformRoles do
  @moduledoc """
  Grants and revokes a platform role by email.

  The operator command is the only caller: `mix lagrange.accounts.grant_role` in
  development and the release's `grant_role/2`, which has no Mix.
  Both run on the deployment, never from a request.

  The actor built here is the only one `User`'s grant policy accepts. It is a
  map, so no session, token or request can produce it.
  """

  alias Lagrange.Accounts.User

  @actor %{id: :platform_role_grant, platform_role_grant?: true}
  @roles %{"curator" => :curator, "none" => nil}

  @doc """
  Sets the platform role of the user with `email`. `role` is `"curator"` or
  `"none"` (or the atom, or `nil`).
  """
  @spec set(String.t(), String.t() | atom() | nil) ::
          {:ok, User.t()} | {:error, :unknown_role | :no_such_user | term()}
  def set(email, role) when is_binary(role) do
    case Map.fetch(@roles, role) do
      {:ok, role} -> set(email, role)
      :error -> {:error, :unknown_role}
    end
  end

  def set(email, role) when role in [:curator, nil] do
    with {:ok, user} <- fetch(email) do
      case role do
        nil ->
          user
          |> Ash.Changeset.for_update(:revoke_platform_role, %{}, actor: @actor)
          |> Ash.update()

        role ->
          user
          |> Ash.Changeset.for_update(:grant_platform_role, %{role: role}, actor: @actor)
          |> Ash.update()
      end
    end
  end

  def set(_email, _role), do: {:error, :unknown_role}

  @doc "The role names the command accepts."
  @spec role_names() :: [String.t()]
  def role_names, do: Map.keys(@roles)

  defp fetch(email) do
    case Lagrange.Accounts.get_user_by_email(email, authorize?: false) do
      {:ok, %User{} = user} -> {:ok, user}
      _ -> {:error, :no_such_user}
    end
  end
end
