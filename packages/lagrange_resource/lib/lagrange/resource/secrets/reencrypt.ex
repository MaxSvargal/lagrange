defmodule Lagrange.Resource.Secrets.Reencrypt do
  @moduledoc """
  Rewrites every declared secret from the previous platform key to the
  current one (`platform/FR-282`); `mix lagrange.secrets.reencrypt` runs it.

  The columns are found by introspection: each attribute of type
  `Lagrange.Resource.Secrets.Encrypted` on a Postgres resource of the
  running product. One transaction per table, on the resource's own repo. A
  value already under the current key is counted and left; a value that opens
  under neither key is left byte-identical and reported by resource and id.
  The tables are read directly, so the database role must be one their
  row-level security admits.
  """

  alias Lagrange.Resource.Secrets.{Encrypted, Key, Sealed}

  @typep target :: %{
           resource: module(),
           repo: module(),
           table: String.t(),
           pk: String.t(),
           columns: [{atom(), String.t(), keyword()}]
         }

  @type outcome :: %{
          resource: module(),
          rewritten: non_neg_integer(),
          current: non_neg_integer(),
          unreadable: [{atom(), String.t()}]
        }

  @doc """
  Re-encrypts every target under the current key. `opts`: `:resources` (the
  resources to cover, default the product's). Answers an error naming the
  variable when no previous key is configured.
  """
  @spec run(keyword()) :: {:ok, [outcome()]} | {:error, String.t()}
  def run(opts \\ []) do
    targets =
      opts
      |> Keyword.get_lazy(:resources, &product_resources/0)
      |> Enum.flat_map(&target/1)

    case Key.previous() do
      nil ->
        {:error, "LAGRANGE_SECRET_PREVIOUS_KEY is not set: there is no key to rotate from"}

      previous ->
        current = Key.current!()
        {:ok, Enum.map(targets, &rewrite(&1, current, previous))}
    end
  end

  @doc """
  `run/1` as operator lines, one per resource, each unreadable value on its
  own line. `{:error, lines}` when a value was unreadable.
  """
  @spec report(keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def report(opts \\ []) do
    with {:ok, outcomes} <- run(opts) do
      text = Enum.map_join(outcomes, "\n", &line/1)
      if Enum.any?(outcomes, &(&1.unreadable != [])), do: {:error, text}, else: {:ok, text}
    end
  end

  defp line(outcome) do
    "#{inspect(outcome.resource)}: #{outcome.rewritten} rewritten, #{outcome.current} already current" <>
      Enum.map_join(outcome.unreadable, "", fn {field, id} ->
        "\n  unreadable #{inspect(outcome.resource)}.#{field} id=#{id}"
      end)
  end

  defp product_resources do
    Lagrange.Config.ash_domains()
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.uniq()
  end

  @spec target(module()) :: [target()]
  defp target(resource) do
    columns =
      for attribute <- Ash.Resource.Info.attributes(resource),
          attribute.type == Encrypted,
          do:
            {attribute.name, to_string(attribute.source || attribute.name), attribute.constraints}

    with true <- Ash.Resource.Info.data_layer(resource) == AshPostgres.DataLayer,
         [_ | _] <- columns,
         [pk] <- Ash.Resource.Info.primary_key(resource) do
      [
        %{
          resource: resource,
          repo: AshPostgres.DataLayer.Info.repo(resource, :mutate),
          table: qualified(resource),
          pk: to_string(pk),
          columns: columns
        }
      ]
    else
      _ -> []
    end
  end

  defp qualified(resource) do
    table = AshPostgres.DataLayer.Info.table(resource)

    case AshPostgres.DataLayer.Info.schema(resource) do
      nil -> ~s("#{table}")
      schema -> ~s("#{schema}"."#{table}")
    end
  end

  defp rewrite(target, current, previous) do
    empty = %{resource: target.resource, rewritten: 0, current: 0, unreadable: []}

    {:ok, outcome} =
      target.repo.transaction(fn ->
        Enum.reduce(target.columns, empty, &column(target, &1, current, previous, &2))
      end)

    update_in(outcome.unreadable, &Enum.reverse/1)
  end

  defp column(target, {field, column, constraints}, current, previous, acc) do
    %{repo: repo, table: table, pk: pk} = target

    rows =
      Ecto.Adapters.SQL.query!(
        repo,
        ~s(SELECT "#{pk}"::text, "#{pk}", "#{column}" FROM #{table} WHERE "#{column}" IS NOT NULL FOR UPDATE),
        []
      ).rows

    Enum.reduce(rows, acc, fn [id_text, id, stored], acc ->
      {:ok, sealed} = Encrypted.cast_stored(stored, constraints)

      case classify(sealed, constraints, current, previous) do
        :current ->
          %{acc | current: acc.current + 1}

        {:rewrite, %Sealed{ciphertext: ciphertext}} ->
          Ecto.Adapters.SQL.query!(
            repo,
            ~s(UPDATE #{table} SET "#{column}" = $1 WHERE "#{pk}" = $2),
            [ciphertext, id]
          )

          %{acc | rewritten: acc.rewritten + 1}

        :unreadable ->
          %{acc | unreadable: [{field, id_text} | acc.unreadable]}
      end
    end)
  end

  defp classify(sealed, constraints, current, previous) do
    with {:error, _} <- Encrypted.open_with(sealed, [current]),
         {:ok, value} <- Encrypted.open_with(sealed, [previous]),
         {:ok, resealed} <- Encrypted.cast_input(value, constraints) do
      {:rewrite, resealed}
    else
      {:ok, _value} -> :current
      _ -> :unreadable
    end
  end
end
