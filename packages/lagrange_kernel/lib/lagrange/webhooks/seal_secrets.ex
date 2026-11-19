defmodule Lagrange.Webhooks.SealSecrets do
  @moduledoc """
  Seals the signing secrets of endpoints stored before they were declared
  secrets (`webhooks/FR-007`): every `secret` and `previous_secret` still in
  clear, recognised by its `whsec_` prefix, which Base64 never begins with.
  One transaction per #{1_000} rows; a second run finds nothing.
  """
  @moduledoc tier: :internal

  alias Lagrange.Resource.Secrets.Encrypted
  alias Lagrange.Webhooks.Endpoint

  @batch 1_000
  @columns ~w(secret previous_secret)

  @doc false
  # Called by the migration that declared the secrets, and by its test.
  @spec run(module()) :: non_neg_integer()
  def run(repo), do: Enum.sum(for column <- @columns, do: column(repo, column, 0))

  defp column(repo, column, sealed) do
    {:ok, count} = repo.transaction(fn -> batch(repo, column) end)
    if count == @batch, do: column(repo, column, sealed + count), else: sealed + count
  end

  defp batch(repo, column) do
    aad = [aad: "#{inspect(Endpoint)}.#{column}"]

    %{rows: rows} =
      repo.query!(
        ~s(SELECT id, "#{column}" FROM webhook_endpoints WHERE "#{column}" LIKE 'whsec\\_%' LIMIT $1 FOR UPDATE),
        [@batch]
      )

    for [id, plaintext] <- rows do
      {:ok, sealed} = Encrypted.cast_input(plaintext, aad)
      {:ok, stored} = Encrypted.dump_to_native(sealed, aad)

      repo.query!(~s(UPDATE webhook_endpoints SET "#{column}" = $1 WHERE id = $2), [stored, id])
    end

    length(rows)
  end
end
