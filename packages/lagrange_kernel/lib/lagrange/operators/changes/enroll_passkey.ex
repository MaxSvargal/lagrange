defmodule Lagrange.Operators.Changes.EnrollPasskey do
  @moduledoc """
  Registers `:enroll_with_passkey`'s passkey for the operator in the action's
  transaction (`operators/FR-014`): a response that does not verify fails the
  enrollment and leaves the link usable.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, operator ->
      Lagrange.Operators.Passkey
      |> Ash.Changeset.for_create(
        :register,
        %{
          challenge_id: Ash.Changeset.get_argument(changeset, :challenge_id),
          response: Ash.Changeset.get_argument(changeset, :response)
        },
        actor: operator,
        authorize?: false,
        context: changeset.context
      )
      |> Ash.create()
      |> case do
        {:ok, _passkey} ->
          {:ok, operator}

        {:error, _error} ->
          {:error,
           Ash.Error.Changes.InvalidArgument.exception(
             field: :response,
             message: "could not be verified"
           )}
      end
    end)
  end
end
