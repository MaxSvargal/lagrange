defmodule Lagrange.Resource.Secrets.Key do
  @moduledoc """
  The platform secret key and the one before it (`platform/FR-280`).

      config :lagrange_resource, Lagrange.Resource.Secrets,
        key: System.fetch_env!("LAGRANGE_SECRET_KEY"),
        previous_key: System.get_env("LAGRANGE_SECRET_PREVIOUS_KEY")

  Each is 32 random bytes, Base64-encoded (`openssl rand -base64 32`). New
  values are sealed under `key`; a value is opened under `key`, then under
  `previous_key`, so a rotation can run while the release serves.

  A decoded key is cached in `persistent_term` under its encoded value, so a
  read allocates nothing and a key changed in configuration is never served
  from a stale cache.
  """

  @variable "LAGRANGE_SECRET_KEY"
  @previous_variable "LAGRANGE_SECRET_PREVIOUS_KEY"
  @bytes 32

  @doc "The current key. Raises, naming the variable, when none is configured."
  @spec current!() :: binary()
  def current! do
    case configured(:key) do
      nil -> raise ArgumentError, elem(check(nil), 1)
      encoded -> decode!(encoded, @variable)
    end
  end

  @doc false
  # The previous key, or `nil` when none is configured; the rotation reads it.
  @spec previous() :: binary() | nil
  def previous do
    case configured(:previous_key) do
      nil -> nil
      encoded -> decode!(encoded, @previous_variable)
    end
  end

  @doc "The keys a value may be opened under, current first."
  @spec readable() :: [binary()]
  def readable, do: Enum.reject([current!(), previous()], &is_nil/1)

  @doc "Decodes and caches the configured keys now, so no later read has to."
  @spec warm() :: :ok
  def warm do
    _ = current!()
    _ = previous()
    :ok
  end

  @doc false
  # `:ok` when `encoded` is a Base64 key of 32 bytes, else `{:error, message}`
  # naming `variable` and how to make a key; the kernel boot check calls it.
  # The message never holds the key.
  @spec check(String.t() | nil, String.t()) :: :ok | {:error, String.t()}
  def check(encoded, variable \\ @variable)
  def check(nil, variable), do: {:error, "#{variable} is not set. " <> how_to_make()}

  def check(encoded, variable) when is_binary(encoded) do
    case Base.decode64(encoded) do
      {:ok, raw} when byte_size(raw) == @bytes ->
        :ok

      {:ok, raw} ->
        {:error,
         "#{variable} must decode to #{@bytes} bytes, got #{byte_size(raw)}. " <> how_to_make()}

      :error ->
        {:error, "#{variable} must be Base64. " <> how_to_make()}
    end
  end

  @doc false
  @spec decode!(String.t(), String.t()) :: binary()
  def decode!(encoded, variable \\ @variable) do
    case :persistent_term.get({__MODULE__, encoded}, :miss) do
      :miss ->
        case check(encoded, variable) do
          :ok ->
            raw = Base.decode64!(encoded)
            :persistent_term.put({__MODULE__, encoded}, raw)
            raw

          {:error, message} ->
            raise ArgumentError, message
        end

      raw ->
        raw
    end
  end

  defp configured(option) do
    Keyword.get(Lagrange.Resource.Config.secrets(), option)
  end

  defp how_to_make,
    do: "Make a key with `openssl rand -base64 32` and keep it with the host's backups."
end
