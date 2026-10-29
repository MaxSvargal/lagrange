defmodule Lagrange.Storage.Objects.ProviderGet do
  @moduledoc """
  The provider path of `assets/FR-005`: a presigned GET for one object, the
  only reference to stored bytes that outlives its check, bounded by a
  lifetime of at most 15 minutes. `ops/contexts.exs` exports it to
  `ModelAccess` alone.
  """
  alias Lagrange.Storage.Objects
  alias Lagrange.Storage.Objects.Presign

  @doc """
  A URL that reads `key` for `ttl` seconds, at most 900. Options: `:now`, the
  signing time.
  """
  @spec presign_get(String.t(), pos_integer(), keyword()) ::
          {:ok, String.t()} | {:error, {:object_store_not_configured, [atom()]}}
  def presign_get(key, ttl, opts \\ []) when is_binary(key) and is_integer(ttl) and ttl > 0 do
    with {:ok, store} <- Objects.configuration() do
      {:ok, Presign.url(store, :get, key, [], Keyword.put(opts, :expires, ttl))}
    end
  end
end
