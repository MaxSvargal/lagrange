defmodule Lagrange.Storage.Objects.Presign do
  @moduledoc """
  Signs one request to the store into a URL valid for at most 15 minutes
  (`assets/FR-005`, `assets/FR-016`), under the store's browser endpoint
  when one is configured. Not exported from `Storage`.

  Options: `:now` (the signing time), `:expires` (seconds, at most 900).
  """
  @moduledoc tier: :internal

  @max_seconds 900

  @doc "The longest a presigned URL is valid, in seconds."
  @spec max_seconds() :: pos_integer()
  def max_seconds, do: @max_seconds

  @doc "A URL signing `method` on `key` with `query` for `store`, a `Objects.configuration/0`."
  @spec url(map(), atom(), String.t(), [{String.t(), String.t()}], keyword()) :: String.t()
  def url(store, method, key, query, opts) do
    expires = min(Keyword.get(opts, :expires, @max_seconds), @max_seconds)

    [
      access_key_id: store.access_key_id,
      secret_access_key: store.secret_access_key,
      region: store.region,
      method: method,
      url: "#{store.endpoint}/#{store.bucket}/#{key}",
      expires: expires,
      datetime: Keyword.get_lazy(opts, :now, &DateTime.utc_now/0),
      query: query
    ]
    |> ReqS3.presign_url()
    |> public_url(store.endpoint, Keyword.get(Lagrange.Storage.Objects.config(), :browser_endpoint))
  end

  defp public_url(url, _endpoint, nil), do: url
  defp public_url(url, _endpoint, ""), do: url
  defp public_url(url, endpoint, public), do: String.replace_prefix(url, endpoint, public)
end
