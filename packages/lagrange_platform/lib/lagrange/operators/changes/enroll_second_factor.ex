defmodule Lagrange.Operators.Changes.EnrollSecondFactor do
  @moduledoc """
  Stores `:enroll`'s TOTP secret once a code from it is confirmed. The secret is stored encrypted; the confirmed
  code's step is recorded, so that code cannot also sign in.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Operators.Totp

  @impl true
  def change(changeset, _opts, _context) do
    secret = Ash.Changeset.get_argument(changeset, :totp_secret)
    code = Ash.Changeset.get_argument(changeset, :totp_code)

    case Totp.verify(secret, code, nil) do
      {:ok, step} ->
        changeset
        |> Ash.Changeset.force_change_attribute(:totp_secret, Totp.encrypt(secret))
        |> Ash.Changeset.force_change_attribute(:totp_last_step, step)
        |> Ash.Changeset.force_change_attribute(:failed_sign_ins, 0)
        |> Ash.Changeset.force_change_attribute(:locked_until, nil)

      :error ->
        Ash.Changeset.add_error(changeset, field: :totp_code, message: "is not valid")
    end
  end
end
