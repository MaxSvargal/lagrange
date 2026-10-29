defmodule Lagrange.Operators.Passkey.Validations.NotLastWayIn do
  @moduledoc """
  Refuses removing an operator's last passkey while no password sign-in would
  remain: no other passkey, and either no password or the deployment's
  password flag off (`operators/FR-014/S5`).

  Runs in the destroy's transaction after locking the operator's row, so two
  removals for one operator are decided one after the other.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  require Ash.Query

  alias Lagrange.Operators.Operator
  alias Lagrange.Operators.Passkey

  @impl true
  def validate(changeset, _opts, _context) do
    passkey = changeset.data
    lock_operator(passkey.operator_id)

    if other_passkey?(passkey) or password_way_in?(passkey.operator_id),
      do: :ok,
      else: {:error, field: :id, message: "is the operator's only way to sign in"}
  end

  defp lock_operator(operator_id) do
    Operator
    |> Ash.Query.filter(id == ^operator_id)
    |> Ash.Query.lock(:for_update)
    |> Ash.Query.select([:id])
    |> Ash.read_one!(authorize?: false)
  end

  defp other_passkey?(%Passkey{id: id, operator_id: operator_id}) do
    Passkey
    |> Ash.Query.filter(operator_id == ^operator_id and id != ^id)
    |> Ash.exists?(authorize?: false)
  end

  defp password_way_in?(operator_id) do
    Lagrange.Config.get_env(:lagrange_platform, :operator_password_auth?, false) == true and
      Operator
      |> Ash.Query.filter(id == ^operator_id and not is_nil(hashed_password))
      |> Ash.exists?(authorize?: false)
  end
end
