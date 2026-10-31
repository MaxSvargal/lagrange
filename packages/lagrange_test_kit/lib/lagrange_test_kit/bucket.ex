defmodule LagrangeTestKit.Bucket do
  @moduledoc """
  A run's own object-store bucket (`testing/FR-086`). Buckets are named
  `lagrange-test-<os pid>-<8 hex>` and created through Garage's admin API with
  the grants and CORS rule `garage-init` gives the shared test bucket. A run
  empties and removes the buckets of runs whose process is gone before it
  creates its own. When anything fails it returns `{:fallback, reason}` and
  never raises, so the suite keeps the shared bucket.
  """
  @moduledoc tier: :internal

  @default_admin "http://127.0.0.1:9003"
  @default_token "axonn-dev-admin-token"
  @name ~r/\A(?:lagrange|axonn)-test-(\d+)-[0-9a-f]{8}\z/
  @cors ~s(<CORSConfiguration><CORSRule><AllowedOrigin>*</AllowedOrigin><AllowedMethod>PUT</AllowedMethod><AllowedHeader>*</AllowedHeader><ExposeHeader>ETag</ExposeHeader><MaxAgeSeconds>3600</MaxAgeSeconds></CORSRule></CORSConfiguration>)
  @timeout 5_000
  @owner %{read: false, write: false, owner: true}

  @doc """
  Sweeps dead runs' buckets and creates this run's. `config` is the object
  store's keyword config (`endpoint`, `region`, `access_key_id`,
  `secret_access_key`); `LAGRANGE_OBJECTS_ADMIN_ENDPOINT` and
  `LAGRANGE_OBJECTS_ADMIN_TOKEN` (or their `AXONN_` names) in `env` name the admin API.
  """
  @spec provision(keyword(), map()) :: {:ok, String.t()} | {:fallback, String.t()}
  def provision(config, env \\ System.get_env()) do
    {:ok, _} = Application.ensure_all_started([:inets, :ssl])
    admin = admin(env)
    sweep(admin, config)
    create(admin, config)
  rescue
    error -> {:fallback, Exception.message(error)}
  catch
    kind, reason -> {:fallback, "#{kind}: #{inspect(reason)}"}
  end

  @doc """
  `config` over the local test object store's connection: `OBJECTS_ENDPOINT`,
  `OBJECTS_BUCKET`, `OBJECTS_REGION`, `OBJECTS_ACCESS_KEY_ID` and
  `OBJECTS_SECRET_ACCESS_KEY` (`LAGRANGE_` or `AXONN_`) in `env`, else Garage's
  development defaults.
  """
  @spec connection(keyword(), map()) :: keyword()
  def connection(config, env \\ System.get_env()) do
    [
      endpoint: "http://127.0.0.1:9002",
      bucket: "axonn-test-assets",
      region: "garage",
      access_key_id: "GKaxonndev",
      secret_access_key: "axonndevsecretkey"
    ]
    |> Enum.map(fn {key, default} ->
      {key,
       LagrangeTestKit.Env.renamed(env, "OBJECTS_#{String.upcase(to_string(key))}") || default}
    end)
    |> Keyword.merge(config)
  end

  @doc "Empties and removes `name`. Never raises."
  @spec remove(String.t(), keyword(), map()) :: :ok
  def remove(name, config, env \\ System.get_env()) do
    drop(admin(env), config, name)
  rescue
    _ -> :ok
  catch
    _, _ -> :ok
  end

  @doc "The buckets among `names` that belong to a run where `alive?.(pid)` is false."
  @spec dead(Enumerable.t(), (non_neg_integer() -> boolean())) :: [String.t()]
  def dead(names, alive?) do
    for name <- names,
        [_, pid] <- [Regex.run(@name, name)],
        not alive?.(String.to_integer(pid)),
        do: name
  end

  defp admin(env) do
    %{
      url:
        String.trim_trailing(
          LagrangeTestKit.Env.renamed(env, "OBJECTS_ADMIN_ENDPOINT") || @default_admin,
          "/"
        ),
      token: LagrangeTestKit.Env.renamed(env, "OBJECTS_ADMIN_TOKEN") || @default_token
    }
  end

  defp sweep(admin, config) do
    by_alias =
      for %{"globalAliases" => aliases, "id" => id} <- admin_call!(admin, :get, "/v2/ListBuckets"),
          name <- aliases,
          into: %{},
          do: {name, id}

    for name <- dead(Map.keys(by_alias), &LagrangeTestKit.Database.os_pid_alive?/1) do
      drop(admin, config, name, by_alias[name])
    end

    :ok
  end

  defp create(admin, config) do
    name =
      "lagrange-test-#{System.pid()}-#{Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)}"

    key = Keyword.fetch!(config, :access_key_id)
    %{"id" => id} = admin_call!(admin, :post, "/v2/CreateBucket", %{globalAlias: name})

    grant =
      &admin_call!(admin, :post, "/v2/#{&2}", %{bucketId: id, accessKeyId: key, permissions: &1})

    try do
      grant.(@owner, "AllowBucketKey")
      s3!(config, :put, "/#{name}", [{"cors", ""}], @cors)
      grant.(%{read: true, write: true, owner: false}, "AllowBucketKey")
      grant.(@owner, "DenyBucketKey")
      {:ok, name}
    rescue
      error ->
        drop(admin, config, name, id)
        {:fallback, Exception.message(error)}
    end
  end

  defp drop(admin, config, name, id \\ nil) do
    id = id || bucket_id(admin, name)

    admin_call!(admin, :post, "/v2/AllowBucketKey", %{
      bucketId: id,
      accessKeyId: Keyword.fetch!(config, :access_key_id),
      permissions: %{read: true, write: true, owner: true}
    })

    empty(config, name)

    admin_call!(admin, :post, "/v2/CleanupIncompleteUploads", %{
      bucketId: id,
      olderThanSecs: 0
    })

    admin_call!(admin, :post, "/v2/DeleteBucket?id=#{id}", nil)
    :ok
  end

  defp bucket_id(admin, name) do
    %{"id" => id} = admin_call!(admin, :get, "/v2/GetBucketInfo?globalAlias=#{name}")
    id
  end

  defp empty(config, name, token \\ nil) do
    query = [{"list-type", "2"}] ++ if(token, do: [{"continuation-token", token}], else: [])
    body = s3!(config, :get, "/#{name}", query, "")

    for [_, key] <- Regex.scan(~r{<Key>([^<]*)</Key>}, body),
        do: s3!(config, :delete, "/#{name}/#{unescape(key)}", [], "")

    case Regex.run(~r{<NextContinuationToken>([^<]*)</NextContinuationToken>}, body) do
      [_, next] -> empty(config, name, unescape(next))
      nil -> :ok
    end
  end

  defp unescape(text) do
    text
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&quot;", "\"")
    |> String.replace("&apos;", "'")
    |> String.replace("&amp;", "&")
  end

  defp admin_call!(admin, method, path, body \\ nil) do
    headers = [{~c"authorization", String.to_charlist("Bearer " <> admin.token)}]
    url = String.to_charlist(admin.url <> path)

    request =
      if method == :get,
        do: {url, headers},
        else: {url, headers, ~c"application/json", if(body, do: Jason.encode!(body), else: "")}

    case http(method, request) do
      {:ok, status, response} when status in 200..299 ->
        if response == "", do: nil, else: Jason.decode!(response)

      {:ok, status, response} ->
        raise "the object store's admin API answered #{status} to #{method} #{path}: #{response}"

      {:error, reason} ->
        raise "the object store's admin API is unreachable: #{inspect(reason)}"
    end
  end

  defp http(method, request) do
    options = [timeout: @timeout, connect_timeout: @timeout]

    case :httpc.request(method, request, options, body_format: :binary) do
      {:ok, {{_, status, _}, _, response}} -> {:ok, status, response}
      {:error, reason} -> {:error, reason}
    end
  end

  defp s3!(config, method, path, query, body) do
    uri = URI.parse(Keyword.fetch!(config, :endpoint))
    host = if uri.port in [80, 443], do: uri.host, else: "#{uri.host}:#{uri.port}"
    now = DateTime.utc_now()
    stamp = Calendar.strftime(now, "%Y%m%dT%H%M%SZ")
    day = Calendar.strftime(now, "%Y%m%d")
    region = Keyword.fetch!(config, :region)
    payload = hex(:crypto.hash(:sha256, body))
    canonical_path = "/" <> Enum.map_join(String.split(path, "/", trim: true), "/", &encode/1)

    canonical_query =
      query |> Enum.sort() |> Enum.map_join("&", fn {k, v} -> encode(k) <> "=" <> encode(v) end)

    signed = "host;x-amz-content-sha256;x-amz-date"

    canonical =
      Enum.join(
        [
          method |> to_string() |> String.upcase(),
          canonical_path,
          canonical_query,
          "host:#{host}\nx-amz-content-sha256:#{payload}\nx-amz-date:#{stamp}\n",
          signed,
          payload
        ],
        "\n"
      )

    scope = "#{day}/#{region}/s3/aws4_request"

    to_sign =
      Enum.join(["AWS4-HMAC-SHA256", stamp, scope, hex(:crypto.hash(:sha256, canonical))], "\n")

    secret = "AWS4" <> Keyword.fetch!(config, :secret_access_key)

    signing_key =
      Enum.reduce(
        [day, region, "s3", "aws4_request"],
        secret,
        &:crypto.mac(:hmac, :sha256, &2, &1)
      )

    authorization =
      "AWS4-HMAC-SHA256 Credential=#{Keyword.fetch!(config, :access_key_id)}/#{scope}, " <>
        "SignedHeaders=#{signed}, Signature=#{hex(:crypto.mac(:hmac, :sha256, signing_key, to_sign))}"

    headers =
      for {k, v} <- [
            {"authorization", authorization},
            {"x-amz-content-sha256", payload},
            {"x-amz-date", stamp}
          ],
          do: {String.to_charlist(k), String.to_charlist(v)}

    suffix = if canonical_query == "", do: "", else: "?" <> canonical_query
    url = String.to_charlist("#{uri.scheme}://#{host}#{canonical_path}#{suffix}")

    request =
      if method in [:get, :delete],
        do: {url, headers},
        else: {url, headers, ~c"application/xml", body}

    case http(method, request) do
      {:ok, status, response} when status in 200..299 ->
        response

      {:ok, status, response} ->
        raise "the object store answered #{status} to #{method} #{path}: #{response}"

      {:error, reason} ->
        raise "the object store is unreachable: #{inspect(reason)}"
    end
  end

  defp encode(text), do: URI.encode(text, &URI.char_unreserved?/1)
  defp hex(binary), do: Base.encode16(binary, case: :lower)
end
