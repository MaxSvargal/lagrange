defmodule Lagrange.Accounts.User.Changes.SignInAfterCommit do
  @moduledoc """
  Mints the session token of a password reset after the transaction
  (`accounts/FR-026`), once `log_out_everywhere` has revoked every token the
  account held, so the new one is not among them.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, user} ->
        {:ok, token, _claims} =
          AshAuthentication.Jwt.token_for_user(
            user,
            %{"purpose" => "user"},
            Ash.Context.to_opts(context)
          )

        {:ok, Ash.Resource.put_metadata(user, :token, token)}

      _changeset, error ->
        error
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end
