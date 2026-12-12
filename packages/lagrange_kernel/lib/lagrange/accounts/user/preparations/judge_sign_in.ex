defmodule Lagrange.Accounts.User.Preparations.JudgeSignIn do
  @moduledoc """
  Judges the password a person signed in with for each organization they
  belong to, and holds the binding of each that refuses it
  (`accounts/FR-070`). Only a record the password strategy signed in, one
  carrying its token, is judged.

  Declared before the strategy's preparation: read hooks run last-added
  first, so this one runs after the password was checked.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Logger

  alias Lagrange.Accounts.Authority

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.after_action(query, fn query, users ->
      password = Ash.Query.get_argument(query, :password)

      for %{__metadata__: %{token: token}} = user <- users,
          is_binary(token) and is_binary(password),
          do: judge(user, password)

      {:ok, users}
    end)
  end

  defp judge(user, password) do
    case Lagrange.Accounts.memberships_for_user(user.id, authorize?: false) do
      {:ok, memberships} ->
        for membership <- memberships,
            match?(
              {:error, _message},
              Authority.judge_sign_in(user, password, membership.tenant_id)
            ),
            is_nil(membership.password_held_at) do
          hold(membership)
        end

      {:error, _reason} ->
        []
    end
  end

  defp hold(membership) do
    with {:error, error} <- Ash.update(membership, %{}, action: :hold_password, authorize?: false) do
      Logger.warning(
        "password hold not recorded in organization #{membership.tenant_id}: " <>
          Exception.message(error),
        tenant_id: membership.tenant_id
      )
    end
  end
end
