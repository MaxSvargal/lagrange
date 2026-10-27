defmodule Lagrange.Accounts.User.Validations.NotOperatorAccount do
  @moduledoc """
  The write side of `Lagrange.Accounts.User.Preparations.NotOperatorAccount`:
  a password reset never lands on an operator's studio
  account, and nobody registers an address in the domain those accounts use.
  Both answer as a bad token or a refused address would, never naming the
  account.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, opts, _context) do
    case Keyword.get(opts, :check, :account) do
      :account -> account(changeset)
      :address -> address(changeset)
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp account(changeset) do
    case Ash.Changeset.get_data(changeset, :operator_id) do
      nil -> :ok
      _operator -> {:error, field: :reset_token, message: "is not valid"}
    end
  end

  defp address(changeset) do
    email =
      changeset
      |> Ash.Changeset.get_argument(:email)
      |> to_string()
      |> String.downcase()

    if String.ends_with?(email, "@" <> Lagrange.Accounts.User.operator_email_domain()),
      do: {:error, field: :email, message: "cannot be used"},
      else: :ok
  end
end
