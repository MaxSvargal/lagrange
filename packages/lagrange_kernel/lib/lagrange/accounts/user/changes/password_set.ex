defmodule Lagrange.Accounts.User.Changes.PasswordSet do
  @moduledoc """
  Tells the product's authority that a password was set, inside the
  action's transaction and after the hash is written (`accounts/FR-069`);
  a refusal rolls the write back with an error on the password field.
  Accepted, it ends every password hold of the person (`accounts/FR-070`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Accounts.Authority
  alias Lagrange.Accounts.Membership

  @impl true
  def init(opts) do
    if opts[:via] in [:registration, :change, :reset],
      do: {:ok, opts},
      else: {:error, "via must be :registration, :change or :reset"}
  end

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, user ->
      case Authority.password_set(user, opts[:via]) do
        :ok ->
          release_holds(user)

        :error ->
          {:error,
           Ash.Error.Changes.InvalidArgument.exception(
             field: :password,
             message: "could not be set, try again"
           )}
      end
    end)
  end

  defp release_holds(user) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id and not is_nil(password_held_at))
    |> Ash.bulk_update(:release_password, %{},
      authorize?: false,
      strategy: [:atomic, :stream],
      return_errors?: true
    )
    |> case do
      %Ash.BulkResult{status: :success} -> {:ok, user}
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end
