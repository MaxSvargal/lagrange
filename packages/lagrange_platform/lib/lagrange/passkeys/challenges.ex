defmodule Lagrange.Passkeys.Challenges do
  @moduledoc """
  Issue, spend and expunge for a passkey challenge resource
  (`Lagrange.Accounts.PasskeyChallenge`, `Lagrange.Operators.PasskeyChallenge`).
  Every call runs `authorize?: false`: no actor reaches a challenge.
  """

  require Ash.Query
  import Ash.Expr, only: [ref: 1]

  @lifetime_seconds 300

  @doc "Seconds a challenge stays spendable."
  @spec lifetime_seconds() :: pos_integer()
  def lifetime_seconds, do: @lifetime_seconds

  @doc "Issues a challenge for `ceremony`, owned by `owner` (`{field, id}`) or by no one."
  @spec issue(module(), atom(), {atom(), Ecto.UUID.t()} | nil) ::
          {:ok, struct()} | {:error, term()}
  def issue(resource, ceremony, owner \\ nil) do
    input =
      case owner do
        {field, id} -> %{field => id, ceremony: ceremony}
        nil -> %{ceremony: ceremony}
      end

    resource
    |> Ash.Changeset.for_create(:issue, input, authorize?: false)
    |> Ash.create()
  end

  @doc """
  Spends the unexpired challenge `id` of `ceremony` and `owner`, returning it to
  exactly one caller. An owner of `:any` matches any owned challenge.
  """
  @spec spend(module(), term(), atom(), {atom(), Ecto.UUID.t() | nil | :any}) ::
          {:ok, struct()} | :error
  def spend(resource, id, ceremony, {field, owner_id}) do
    with {:ok, id} <- Ecto.UUID.cast(id) do
      result =
        resource
        |> Ash.Query.filter(id == ^id and ceremony == ^ceremony)
        |> owned_by(field, owner_id)
        |> Ash.bulk_destroy(:spend, %{},
          authorize?: false,
          select: [:id, :challenge, :ceremony, field, :expires_at],
          strategy: [:atomic],
          return_records?: true,
          return_errors?: true
        )

      case result do
        %Ash.BulkResult{status: :success, records: [challenge]} -> {:ok, challenge}
        _none -> :error
      end
    end
  end

  defp owned_by(query, field, nil), do: Ash.Query.filter(query, is_nil(^ref(field)))
  defp owned_by(query, field, :any), do: Ash.Query.filter(query, not is_nil(^ref(field)))
  defp owned_by(query, field, id), do: Ash.Query.filter(query, ^ref(field) == ^id)

  @doc "Removes every expired challenge of `resource`."
  @spec expunge(module()) :: :ok | {:error, term()}
  def expunge(resource) do
    case Ash.bulk_destroy(resource, :expunge_expired, %{},
           authorize?: false,
           strategy: [:atomic],
           return_errors?: true
         ) do
      %Ash.BulkResult{status: :success} -> :ok
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end
end
