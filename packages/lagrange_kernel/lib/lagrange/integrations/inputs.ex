defmodule Lagrange.Integrations.Inputs do
  @moduledoc """
  A connection's settings and credentials as a provider reads them
  (`platform/FR-292`): settings validated by the provider's
  `settings_schema/0`, credentials holding only its `secret_fields/0`, both
  keyed by atom, and the `Lagrange.Integrations.Context` built from them for
  one call.
  """
  @moduledoc tier: :internal

  require Lagrange.Resource.Secrets

  alias Lagrange.Integrations.{Connection, Context, Failure}

  @doc "`settings` validated by `adapter`'s schema, defaults filled, keyed by atom."
  @spec settings(module(), map() | nil) :: {:ok, map()} | {:error, String.t()}
  def settings(adapter, settings) do
    schema = adapter.settings_schema()

    with {:ok, keyword} <- keyed(settings || %{}, Keyword.keys(schema), "setting") do
      case Spark.Options.validate(keyword, schema) do
        {:ok, valid} -> {:ok, Map.new(valid)}
        {:error, error} -> {:error, Exception.message(error)}
      end
    end
  end

  @doc """
  `credentials` keyed by atom, refusing a field `adapter` does not declare
  secret and a declared one left out or blank.
  """
  @spec credentials(module(), map() | nil) :: {:ok, map()} | {:error, String.t()}
  def credentials(adapter, credentials) do
    with {:ok, keyword} <- keyed(credentials || %{}, adapter.secret_fields(), "credential") do
      case Enum.find(adapter.secret_fields(), &(keyword[&1] in [nil, ""])) do
        nil -> {:ok, Map.new(keyword)}
        missing -> {:error, "missing credential #{inspect(to_string(missing))}"}
      end
    end
  end

  @doc """
  The context for one call through `connection` to `adapter`: its settings
  and its revealed credentials, and `reference` for the message (`nil` for a
  check).
  """
  @spec context(Connection.t(), module(), String.t() | nil) ::
          {:ok, Context.t()} | {:error, Failure.t()}
  def context(%Connection{} = connection, adapter, reference) do
    with {:ok, stored} <- reveal(connection),
         {:ok, secrets} <- credentials(adapter, stored),
         {:ok, settings} <- settings(adapter, connection.settings) do
      {:ok,
       %Context{
         tenant_id: connection.tenant_id,
         connection_id: connection.id,
         provider: connection.provider,
         adapter: adapter,
         reference: reference,
         settings: settings,
         secrets: secrets
       }}
    else
      {:error, %Failure{} = failure} ->
        {:error, failure}

      {:error, reason} ->
        {:error, %Failure{reason: reason, permanent?: true, needs_person?: true}}
    end
  end

  defp reveal(connection) do
    case Lagrange.Resource.Secrets.reveal(connection, :credentials) do
      {:ok, credentials} ->
        {:ok, credentials}

      {:error, _error} ->
        {:error,
         %Failure{
           reason: "the connection's credentials do not open",
           permanent?: true,
           needs_person?: true
         }}
    end
  end

  defp keyed(map, allowed, word) when is_map(map) do
    Enum.reduce_while(map, {:ok, []}, fn {key, value}, {:ok, acc} ->
      case Enum.find(allowed, &(to_string(&1) == to_string(key))) do
        nil -> {:halt, {:error, "unknown #{word} #{inspect(to_string(key))}"}}
        name -> {:cont, {:ok, [{name, value} | acc]}}
      end
    end)
  end

  defp keyed(_other, _allowed, word), do: {:error, "the #{word}s are not a map"}
end
