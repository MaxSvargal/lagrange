defmodule Lagrange.Accounts.User.Validations.RegistrationOpen do
  @moduledoc """
  Refuses a registration when the product admits only invited people
  (`accounts/FR-059`) and no pending invitation names the address.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    if Lagrange.Accounts.SignIn.open_registration?() or invited?(changeset) do
      :ok
    else
      {:error, field: :email, message: "registration is by invitation only"}
    end
  end

  defp invited?(changeset) do
    case Ash.Changeset.get_argument(changeset, :email) do
      nil ->
        false

      email ->
        Lagrange.Accounts.Invitation
        |> Ash.Query.for_read(:pending_for_email, %{email: email}, authorize?: false)
        |> Ash.exists?(authorize?: false)
    end
  end
end
