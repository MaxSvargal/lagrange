defmodule Axonn.Storage.Objects do
  @moduledoc """
  Where one asset's bytes live in the object store.

  `Axonn.Storage.Filesystem` is this module's sibling and its model: that one
  derives a run's directory on this host, this one derives an asset's key in
  a bucket. The vocabulary is deliberately the same, because the failure
  being prevented is the same one.

  ## ⚠️ The key is derived, never supplied

  No function here takes a key. A caller hands over the tenant and the asset
  and gets back the one key they imply, so no writer can put one tenant's
  material under another's prefix.

  ## Refuses rather than repairs

  ⚠️ A segment that would escape its prefix is refused, not sanitised: a
  repaired key is a working write to the wrong place.

  ## The error names the field and never the value

  `{:unsafe_object_segment, :tenant_id}` carries no part of what failed, as
  `segment/2` in `Axonn.Storage.Filesystem` does.

  ## `assets/` is an interposed literal

  A key is `<tenant_id>/assets/<asset_id>`, so a second kind of object in the
  bucket cannot collide with an asset.

  ## Configuration is absent by default and the refusal is the feature

  `config/config.exs` supplies no endpoint, bucket or credential — the same
  shape as the storage root. A default of
  the development stack's `127.0.0.1:9002` would let a node whose operator
  forgot the variable write tenant material to whatever answers on that port,
  succeeding on a laptop and failing — or worse, succeeding — on a server.
  """

  # 25 MB. Sized to the thing being stored -- a screenshot, a photograph, a
  # design PDF -- rather than to what the store could hold. The cap exists so a
  # single upload cannot become the platform's storage bill or its memory
  # ceiling: the body is held whole in the BEAM on both the read and the write
  # path, which is what makes a number here necessary rather than merely tidy.
  @max_bytes 25_000_000

  require Logger

  @type refusal ::
          {:object_store_not_configured, [atom()]}
          | {:object_too_large, pos_integer()}
          | {:object_store_refused, pos_integer()}
          | {:object_transport_failed, term()}
          | {:object_body_not_bytes, atom()}
          | :object_not_found

  @doc """
  The configured object store, as a keyword list.

  Every key may be missing. `configuration/0` turns the absences into one named
  refusal rather than letting each caller discover them separately.
  """
  @spec config() :: keyword()
  def config do
    Axonn.Config.get_env(:axonn, __MODULE__, [])
  end

  @doc """
  The object key one asset's bytes live under: `<tenant_id>/assets/<asset_id>`.

  Takes the asset's own identity as a map, so the tenant cannot be omitted or
  substituted by a caller. An `Axonn.Assets.Asset` struct satisfies it.

  Returns one of:

    * `{:ok, key}`
    * `{:error, {:unsafe_object_segment, :tenant_id | :asset_id}}`
    * `{:error, {:identity_incomplete, [atom()]}}`

  ⚠️ It does not touch the store. A key resolver with an effect could not be
  called to *ask* where an asset is — which the removal path does before it
  deletes anything.
  """
  @spec key(map()) ::
          {:ok, String.t()}
          | {:error, {:unsafe_object_segment, atom()} | {:identity_incomplete, [atom()]}}
  def key(%{tenant_id: tenant_id, id: asset_id}) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, asset} <- segment(asset_id, :asset_id) do
      {:ok, Enum.join([tenant, "assets", asset], "/")}
    end
  end

  def key(identity) when is_map(identity) do
    {:error, {:identity_incomplete, [:tenant_id, :id] -- Map.keys(identity)}}
  end

  @doc """
  Where a gallery template's picture lives:
  `platform/templates/<slug>/<digest>/<file>`.

  ⚠️ `platform/` is not a UUID, so it cannot be any tenant's prefix, and the
  segments get the same refusals a tenant key does. `file` is one of the two
  names the recorder writes; anything else is refused, so the picture route
  can pass a request's path segment here without first deciding it is safe.
  """
  @spec template_key(term(), term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def template_key(slug, digest, file) when file in ["preview.webp", "poster.webp"] do
    with {:ok, slug} <- segment(slug, :slug),
         {:ok, digest} <- segment(digest, :digest) do
      {:ok, Enum.join(["platform", "templates", slug, digest, file], "/")}
    end
  end

  def template_key(_slug, _digest, _file), do: {:error, {:unsafe_object_segment, :file}}

  @doc """
  Where a tool call's whole result lives (`agents/FR-433`):
  `<tenant_id>/transcripts/<run_id>/<tool_use_id>`.
  """
  @spec transcript_key(term(), term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def transcript_key(tenant_id, run_id, tool_use_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, run} <- segment(run_id, :run_id),
         {:ok, call} <- segment(tool_use_id, :tool_use_id) do
      {:ok, Enum.join([tenant, "transcripts", run, call], "/")}
    end
  end

  @doc """
  Where a compacted run's whole event stream lives (`agents/FR-431`):
  `<tenant_id>/transcripts/<run_id>/events.jsonl.gz`.
  """
  @spec run_archive_key(term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def run_archive_key(tenant_id, run_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, run} <- segment(run_id, :run_id) do
      {:ok, Enum.join([tenant, "transcripts", run, "events.jsonl.gz"], "/")}
    end
  end

  @doc """
  Where an `:object` artifact's bytes live (`agents/FR-402`):
  `<tenant_id>/artifacts/<id>`. Raises on an unsafe segment.
  """
  @spec artifact_key(%{tenant_id: term(), id: term()}) :: String.t()
  def artifact_key(%{tenant_id: tenant_id, id: id}) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, artifact} <- segment(id, :id) do
      Enum.join([tenant, "artifacts", artifact], "/")
    else
      {:error, reason} -> raise ArgumentError, "unsafe artifact key: #{inspect(reason)}"
    end
  end

  @doc """
  The prefix every one of a tenant's objects is under: `<tenant_id>/`.

  Exported so a test asserts confinement against the derivation rather than
  restating the layout as a literal.
  """
  @spec tenant_prefix(term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, :tenant_id}}
  def tenant_prefix(tenant_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id) do
      {:ok, tenant <> "/"}
    end
  end

  @doc """
  The byte cap one object may not exceed, in bytes.

  Exported so a caller and a test assert against the module's number rather
  than restating it.
  """
  @spec max_bytes() :: pos_integer()
  def max_bytes, do: @max_bytes

  @doc """
  Writes bytes under a derived key.

  ⚠️ Takes a key produced by `key/1` rather than deriving one itself, because
  the write path needs the key twice — once to write and once to record on the
  asset — and deriving it in two places is two chances to derive it differently.
  `Axonn.Assets` is the only caller and derives once.

  Returns `:ok`, or one of the refusals in `t:refusal/0`.

  ⚠️ A body over `max_bytes/0` is a **refusal, never a truncation**. A
  half-written object that the record then describes as whole is worse than
  no object at all — it looks like success, and every reader after it
  inherits the lie.
  """
  @spec put(String.t(), binary(), String.t(), keyword()) :: :ok | {:error, refusal()}
  def put(key, body, content_type, opts \\ [])
      when is_binary(key) and is_binary(body) and is_binary(content_type) do
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    if byte_size(body) > limit do
      {:error, {:object_too_large, limit}}
    else
      request(:put, key, opts,
        body: body,
        headers: [{"content-type", content_type}]
      )
      |> case do
        {:ok, %{status: status}} when status in 200..299 -> :ok
        other -> refuse(other, key)
      end
    end
  end

  @doc """
  Reads the bytes under a key.

  Returns `{:ok, %{body: binary(), content_type: String.t() | nil}}`, or a
  refusal. `{:error, :object_not_found}` is its own answer rather than an
  empty body: "the bytes are not there" must be distinguishable from "the
  bytes are zero-length", and a record can legitimately describe an empty
  file.
  """
  @spec get(String.t(), keyword()) ::
          {:ok, %{body: binary(), content_type: String.t() | nil}} | {:error, refusal()}
  def get(key, opts \\ []) when is_binary(key) do
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    case request(:get, key, opts, []) do
      {:ok, %{status: status, body: body} = response} when status in 200..299 ->
        cond do
          not is_binary(body) ->
            {:error, {:object_body_not_bytes, type_of(body)}}

          byte_size(body) > limit ->
            {:error, {:object_too_large, limit}}

          true ->
            {:ok, %{body: body, content_type: header(response, "content-type")}}
        end

      other ->
        refuse(other, key)
    end
  end

  @doc """
  Removes the bytes under a key.

  ⚠️ A key that is already absent is `:ok`, not a refusal. The removal must
  be able to run twice — the record is deleted last, so a retry after a
  crash between the two halves re-issues this call — and a delete that
  failed on absence would make the second attempt permanently impossible.
  """
  @spec delete(String.t(), keyword()) :: :ok | {:error, refusal()}
  def delete(key, opts \\ []) when is_binary(key) do
    case request(:delete, key, opts, []) do
      {:ok, %{status: status}} when status in 200..299 or status == 404 -> :ok
      other -> refuse(other, key)
    end
  end

  @doc """
  Removes every object under one tenant's prefix (`tenancy/FR-015`).

  Lists with `ListObjectsV2` and deletes each page with one `DeleteObjects`.
  An empty prefix is `:ok`, and so is a store that is not configured: nothing
  can have been stored in it.
  """
  @spec delete_prefix(term(), keyword()) ::
          :ok | {:error, refusal() | {:unsafe_object_segment, :tenant_id}}
  def delete_prefix(tenant_id, opts \\ []) do
    with {:ok, prefix} <- tenant_prefix(tenant_id) do
      case configuration() do
        {:ok, _store} ->
          delete_pages(prefix, nil, opts)

        {:error, {:object_store_not_configured, missing}} ->
          Logger.info("object store not configured; no objects to remove",
            missing: missing
          )

          :ok
      end
    end
  end

  defp delete_pages(prefix, token, opts) do
    params =
      [{"list-type", "2"}, {"prefix", prefix}] ++
        if(token, do: [{"continuation-token", token}], else: [])

    with {:ok, %{status: 200, body: %{"ListBucketResult" => listing}}} <-
           request(:get, "", opts, params: params, decode_body: true),
         :ok <- delete_keys(listing |> Map.get("Contents", []) |> Enum.map(& &1["Key"]), opts) do
      case listing do
        %{"IsTruncated" => "true", "NextContinuationToken" => next} ->
          delete_pages(prefix, next, opts)

        _ ->
          :ok
      end
    else
      {:ok, %{status: 200}} -> {:error, {:object_store_refused, 200}}
      other -> refuse(other, prefix)
    end
  end

  defp delete_keys([], _opts), do: :ok

  defp delete_keys(keys, opts) do
    body =
      ~s|<Delete><Quiet>true</Quiet>| <>
        Enum.map_join(keys, &"<Object><Key>#{xml_escape(&1)}</Key></Object>") <>
        "</Delete>"

    md5 = :crypto.hash(:md5, body) |> Base.encode64()

    case request(:post, "", opts,
           params: [{"delete", ""}],
           body: body,
           headers: [{"content-type", "application/xml"}, {"content-md5", md5}]
         ) do
      {:ok, %{status: 200, body: response}} ->
        if is_binary(response) and String.contains?(response, "<Error>"),
          do: {:error, {:object_store_refused, 200}},
          else: :ok

      other ->
        refuse(other, "")
    end
  end

  defp xml_escape(value) do
    value
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end

  # ⚠️ The refusal carries the status, never the key or the body: both embed a
  # tenant id.
  defp refuse({:ok, %{status: 404}}, _key), do: {:error, :object_not_found}
  defp refuse({:ok, %{status: status}}, _key), do: {:error, {:object_store_refused, status}}
  defp refuse({:error, {:object_store_not_configured, _} = reason}, _key), do: {:error, reason}
  defp refuse({:error, reason}, _key), do: {:error, {:object_transport_failed, reason}}

  defp request(method, key, opts, extra) do
    with {:ok, store} <- configuration() do
      transport = Keyword.get(opts, :transport, &default_transport/1)

      transport.(%{
        method: method,
        key: key,
        store: store,
        body: Keyword.get(extra, :body),
        headers: Keyword.get(extra, :headers, []),
        params: Keyword.get(extra, :params, []),
        decode_body: Keyword.get(extra, :decode_body, false),
        receive_timeout: Keyword.get(opts, :receive_timeout)
      })
    end
  end

  @doc """
  The configured store as a map, or a refusal naming the keys that are absent.

  ⚠️ The refusal names the **keys** and never their values, for the reason
  `segment/2` gives — and here the values are credentials, so the rule that is
  a discipline elsewhere is the whole point here.
  """
  @spec configuration() :: {:ok, map()} | {:error, {:object_store_not_configured, [atom()]}}
  def configuration do
    store = config()

    required = [:endpoint, :bucket, :region, :access_key_id, :secret_access_key]

    case Enum.reject(required, fn key -> present?(Keyword.get(store, key)) end) do
      [] ->
        {:ok, Map.new(required, fn key -> {key, Keyword.fetch!(store, key)} end)}

      missing ->
        {:error, {:object_store_not_configured, missing}}
    end
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_), do: false

  # ⚠️ Endpoint and credentials are passed as options: otherwise
  # `ReqS3.handle_s3_url/1` reads stray `AWS_*` variables and signs for a real
  # account nobody chose.
  #
  # `redirect: false`, so the configuration and not a `3xx` picks the
  # destination; `decode_body: false`, so stored JSON comes back as bytes.
  defp default_transport(
         %{method: method, key: key, store: store, body: body, headers: headers} = request
       ) do
    # ⚠️ `:aws_endpoint_url_s3` goes to `ReqS3.attach/2`, never `Req.new/1`,
    # which raises on it. Only real Garage catches this; injected-transport
    # tests do not.
    Req.new(
      url: "s3://#{store.bucket}/#{key}",
      method: method,
      body: body,
      headers: headers,
      params: request[:params] || [],
      redirect: false,
      decode_body: request[:decode_body] || false,
      receive_timeout: request[:receive_timeout] || 15_000,
      retry: if(request[:receive_timeout], do: false, else: :safe_transient),
      aws_sigv4: [
        service: :s3,
        region: store.region,
        access_key_id: store.access_key_id,
        secret_access_key: store.secret_access_key
      ]
    )
    |> ReqS3.attach(aws_endpoint_url_s3: store.endpoint)
    |> Req.request()
    |> case do
      {:ok, response} ->
        {:ok, %{status: response.status, headers: response.headers, body: response.body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp header(%{headers: headers}, name) when is_map(headers) do
    headers |> Map.get(name, []) |> List.wrap() |> List.first()
  end

  defp header(%{headers: headers}, name) when is_list(headers) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(to_string(key)) == name, do: value |> List.wrap() |> List.first()
    end)
  end

  defp header(_response, _name), do: nil

  defp type_of(value) when is_map(value), do: :map
  defp type_of(value) when is_list(value), do: :list
  defp type_of(value) when is_nil(value), do: nil
  defp type_of(_value), do: :other

  # ⚠️ Checked as bytes, not as a path: a store keeps `a/../b` literally and a
  # later consumer resolves it. Separator, traversal and empty segment refused.
  #
  # ⚠️ `%2F` and `%2E%2E` are refused too. The key travels in a URL path on the
  # way to the store, so a segment carrying its own escaping decides where it
  # lands after this check has already approved it.
  defp segment(value, field) when is_binary(value) do
    cond do
      value == "" ->
        {:error, {:unsafe_object_segment, field}}

      value in [".", ".."] ->
        {:error, {:unsafe_object_segment, field}}

      String.contains?(value, ["/", "\\", <<0>>]) ->
        {:error, {:unsafe_object_segment, field}}

      String.contains?(String.downcase(value), ["%2f", "%5c", "%2e"]) ->
        {:error, {:unsafe_object_segment, field}}

      String.starts_with?(value, ".") ->
        {:error, {:unsafe_object_segment, field}}

      true ->
        {:ok, value}
    end
  end

  defp segment(_value, field), do: {:error, {:unsafe_object_segment, field}}
end
