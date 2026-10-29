defmodule Lagrange.Accounts.User.Validations.NotLocked do
  @moduledoc """
  Refuses a write that would sign a locked account in: a password reset and an
  address confirmation each mint a session token. The link may still be valid;
  the lock alone stands between it and a session.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_data(changeset, :sign_in_locked_at) do
      nil -> :ok
      _locked_at -> {:error, field: :sign_in_locked_at, message: "this account cannot sign in"}
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)
end
