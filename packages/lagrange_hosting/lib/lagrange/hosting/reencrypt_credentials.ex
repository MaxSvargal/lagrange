defmodule Lagrange.Hosting.ReencryptCredentials do
  @moduledoc """
  Rewrites every `AshSandbox.EncryptedSecret` column from the previous key to
  the configured one (`back-up-and-restore-the-platform` D7, FR-043/S4).

  The columns are found by introspecting the resources of the product's Ash
  domains, so a new encrypted attribute is covered without an edit here. One
  transaction per table; a value that decrypts under neither key is left
  byte-identical and reported by table and id.
  """
  @moduledoc tier: :public

  @type outcome :: %{
          table: String.t(),
          rewritten: non_neg_integer(),
          current: non_neg_integer(),
          unreadable: [{String.t(), String.t()}]
        }

  @type target :: %{
          table: String.t(),
          schema: String.t() | nil,
          pk: String.t(),
          columns: [String.t()]
        }

  @iv 12
  @tag 16

  @doc "Every table with an encrypted column, its primary key and those columns."
  @spec targets() :: [target()]
  def targets do
    :lagrange_kernel
    |> Lagrange.Config.get_env(:product)
    |> Application.get_application()
    |> Lagrange.Config.ash_domains()
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.flat_map(&resource_target/1)
  end

  defp resource_target(resource) do
    columns =
      for attribute <- Ash.Resource.Info.attributes(resource),
          attribute.type == AshSandbox.EncryptedSecret,
          do: to_string(attribute.source || attribute.name)

    with true <- Ash.Resource.Info.data_layer(resource) == AshPostgres.DataLayer,
         [_ | _] <- columns,
         [pk] <- Ash.Resource.Info.primary_key(resource) do
      [
        %{
          table: AshPostgres.DataLayer.Info.table(resource),
          schema: AshPostgres.DataLayer.Info.schema(resource),
          pk: to_string(pk),
          columns: columns
        }
      ]
    else
      _ -> []
    end
  end

  @doc """
  Re-encrypts each target under the configured key. `opts`: `:previous_key`
  (Base64, default this module's configured `:previous_key`), `:repo`, `:targets`.
  """
  @spec run(keyword()) :: {:ok, [outcome()]} | {:error, String.t()}
  def run(opts \\ []) do
    repo = Keyword.get_lazy(opts, :repo, &Lagrange.Resource.repo/0)
    targets = Keyword.get_lazy(opts, :targets, &targets/0)

    previous =
      Keyword.get_lazy(opts, :previous_key, fn ->
        Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:previous_key]
      end)

    with {:ok, old} <- decode_key(previous) do
      {:ok, Enum.map(targets, &reencrypt(repo, &1, old))}
    end
  end

  @placeholder_secret "rehearsal-placeholder"

  @doc """
  Overwrites every encrypted column of `repo` with one placeholder encrypted
  under the key this process started with (`platform/FR-229`): the rehearsal
  export's rewrite, so a credential no longer opens under the production key.
  """
  @spec rehearsal_rewrite(module(), keyword()) :: :ok
  def rehearsal_rewrite(repo, opts \\ []) do
    {:ok, placeholder} = AshSandbox.EncryptedSecret.dump_to_native(@placeholder_secret, [])

    for target <- Keyword.get_lazy(opts, :targets, &targets/0), column <- target.columns do
      Ecto.Adapters.SQL.query!(
        repo,
        ~s|UPDATE #{quoted(target)} SET "#{column}" = $1 WHERE "#{column}" IS NOT NULL|,
        [placeholder]
      )
    end

    :ok
  end

  defp quoted(%{schema: nil, table: table}), do: ~s("#{table}")
  defp quoted(%{schema: schema, table: table}), do: ~s("#{schema}"."#{table}")

  @doc "`run/1` as an operator line."
  @spec report() :: {:ok, String.t()} | {:error, String.t()}
  def report do
    with {:ok, outcomes} <- run() do
      lines = Enum.map(outcomes, &line/1)

      if Enum.any?(outcomes, &(&1.unreadable != [])),
        do: {:error, Enum.join(lines, "\n")},
        else: {:ok, Enum.join(lines, "\n")}
    end
  end

  defp line(%{table: table} = outcome) do
    "#{table}: #{outcome.rewritten} rewritten, #{outcome.current} already current" <>
      Enum.map_join(outcome.unreadable, "", fn {column, id} ->
        "\n  unreadable #{table}.#{column} id=#{id}"
      end)
  end

  defp decode_key(nil), do: {:error, "the previous key (`:previous_key`) is not configured"}

  defp decode_key(encoded) do
    case Base.decode64(encoded) do
      {:ok, key} when byte_size(key) == 32 -> {:ok, key}
      _ -> {:error, "the previous key (`:previous_key`) is not 32 bytes of Base64"}
    end
  end

  defp reencrypt(repo, target, old) do
    {:ok, outcome} =
      repo.transaction(fn ->
        Enum.reduce(target.columns, empty(target), &column(repo, target, &1, old, &2))
      end)

    update_in(outcome.unreadable, &Enum.reverse/1)
  end

  defp empty(target), do: %{table: target.table, rewritten: 0, current: 0, unreadable: []}

  defp column(repo, target, column, old, acc) do
    qualified = qualified(target)

    rows =
      Ecto.Adapters.SQL.query!(
        repo,
        ~s(SELECT "#{target.pk}"::text, "#{target.pk}", "#{column}" FROM #{qualified} WHERE "#{column}" IS NOT NULL FOR UPDATE),
        []
      ).rows

    Enum.reduce(rows, acc, fn [id_text, id, stored], acc ->
      case classify(stored, old) do
        :current ->
          %{acc | current: acc.current + 1}

        {:rewrite, encrypted} ->
          Ecto.Adapters.SQL.query!(
            repo,
            ~s(UPDATE #{qualified} SET "#{column}" = $1 WHERE "#{target.pk}" = $2),
            [encrypted, id]
          )

          %{acc | rewritten: acc.rewritten + 1}

        :unreadable ->
          %{acc | unreadable: [{column, id_text} | acc.unreadable]}
      end
    end)
  end

  defp qualified(%{schema: nil, table: table}), do: ~s("#{table}")
  defp qualified(%{schema: schema, table: table}), do: ~s("#{schema}"."#{table}")

  defp classify(stored, old) do
    with :error <- AshSandbox.EncryptedSecret.cast_stored(stored, []) |> current(),
         {:ok, plaintext} <- decrypt(stored, old),
         {:ok, encrypted} <- AshSandbox.EncryptedSecret.dump_to_native(plaintext, []) do
      {:rewrite, encrypted}
    else
      :current -> :current
      _ -> :unreadable
    end
  end

  defp current({:ok, _}), do: :current
  defp current(_), do: :error

  defp decrypt(stored, key) do
    with {:ok, raw} <- Base.decode64(stored),
         <<iv::binary-size(@iv), tag::binary-size(@tag), ciphertext::binary>> <- raw,
         plaintext when is_binary(plaintext) <-
           :crypto.crypto_one_time_aead(:aes_256_gcm, key, iv, ciphertext, "", tag, false) do
      {:ok, plaintext}
    else
      _ -> :error
    end
  end
end
