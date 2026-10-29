defmodule Lagrange.Accounts.SignInLockReachTest do
  @moduledoc """
  Every way into a session holds the sign-in lock (`accounts/FR-022/S2`), read off the resource rather than listed by hand, so an action
  a strategy or add-on gains later is named here the day it arrives.

  A way in is a read that returns a session token (it declares `:token`
  metadata) or resolves a session (`:get_by_subject`), and an update that
  mints one (`AshAuthentication.GenerateTokenChange`). Creates are not ways
  in for a locked account: the account does not exist yet.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Accounts.User
  alias Lagrange.Accounts.User.Preparations.RefuseLocked
  alias Lagrange.Accounts.User.Validations.NotLocked

  defp module_of({module, _opts}), do: module
  defp module_of(module), do: module

  defp sign_in_reads do
    User
    |> Ash.Resource.Info.actions()
    |> Enum.filter(fn action ->
      action.type == :read and
        (action.name == :get_by_subject or Enum.any?(action.metadata, &(&1.name == :token)))
    end)
  end

  defp token_minting_updates do
    User
    |> Ash.Resource.Info.actions()
    |> Enum.filter(fn action ->
      action.type == :update and
        Enum.any?(action.changes, fn
          %Ash.Resource.Change{change: change} ->
            module_of(change) == AshAuthentication.GenerateTokenChange

          _validation ->
            false
        end)
    end)
  end

  @tag subject:
         "Lagrange.Accounts.User.Preparations.RefuseLocked/read-signs-resolves-session-refuses"
  test "every read that signs in or resolves a session refuses a locked account" do
    reads = sign_in_reads()

    assert Enum.map(reads, & &1.name) |> Enum.sort() ==
             Enum.sort([
               :get_by_subject,
               :sign_in_with_passkey,
               :sign_in_with_password,
               :sign_in_with_token,
               :sign_in_with_remember_me
             ])

    missing =
      for action <- reads,
          not Enum.any?(action.preparations, &(module_of(&1.preparation) == RefuseLocked)),
          do: action.name

    assert missing == [], "sign-in reads without #{inspect(RefuseLocked)}: #{inspect(missing)}"
  end

  @tag subject:
         "Lagrange.Accounts.User.Preparations.RefuseLocked/update-mints-session-token-refuses"
  test "every update that mints a session token refuses a locked account" do
    updates = token_minting_updates()

    assert Enum.map(updates, & &1.name) |> Enum.sort() ==
             Enum.sort([:confirm, :reset_password_with_token])

    missing =
      for action <- updates,
          not Enum.any?(action.changes, fn
            %Ash.Resource.Validation{validation: validation} ->
              module_of(validation) == NotLocked

            _change ->
              false
          end),
          do: action.name

    assert missing == [],
           "token-minting updates without #{inspect(NotLocked)}: #{inspect(missing)}"
  end
end
