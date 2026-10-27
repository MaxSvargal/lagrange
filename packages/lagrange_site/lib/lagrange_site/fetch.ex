defmodule LagrangeSite.Fetch do
  @moduledoc """
  The only way a reference assembly reaches the network.

  `LagrangeSite.Address` decides where a fetch may go; this decides
  how, closing holes the address check alone leaves open: the client connects
  to the resolved address, never the name (the hostname travels only as
  `Host:` and TLS SNI, so nothing re-resolves after approval); redirects are
  followed by this module, not the client (`redirect: false`, and every `3xx`
  re-enters the address check with its `Location` before anything connects);
  and a body over the cap is refused with its own reason rather than
  truncated, since a half-captured page looks like success.

  `get/2` takes an injectable `:transport`, so a refused destination can be
  attempted directly rather than only observed as unreached.
  """

  alias LagrangeSite.Address

  # Small and fixed. A legitimate site redirects once or twice -- http to https,
  # bare domain to www. A chain longer than this is either a loop or someone
  # walking the guard.
  @max_hops 5

  # 5 MB. A page and its subresources are fetched one at a time, each through
  # this module, so the cap is per response rather than per capture.
  @max_bytes 5_000_000

  # 500 KB, for stylesheets only.
  #
  # ⚠️ A separate number, not a lower `@max_bytes`: that is the memory-safety
  # cap for pages, search answers and scripts, which may legitimately be large.
  #
  # ⚠️ Enforced by `collector/1` as bytes arrive, so one huge sheet met first
  # cannot spend the whole aggregate budget.
  @max_stylesheet_bytes 500_000

  @type refusal ::
          Address.refusal()
          | %{kind: :too_many_redirects, hops: pos_integer(), url: String.t()}
          | %{kind: :redirect_without_location, url: String.t()}
          | %{kind: :redirect_on_write, url: String.t(), method: atom()}
          | %{kind: :response_too_large, url: String.t(), limit: pos_integer()}
          | %{kind: :transport_failed, url: String.t(), reason: term()}
          | %{kind: :body_not_bytes, url: String.t(), got: atom()}

  @type response :: %{url: String.t(), status: pos_integer(), headers: map(), body: binary()}

  @doc """
  Fetches one URL under the whole policy, or refuses and says why.

  Options: `:resolver` and `:transport` for tests, `:max_hops`, `:max_bytes`.
  """
  @spec get(String.t(), keyword()) :: {:ok, response()} | {:error, refusal()}
  def get(url, opts \\ []) when is_binary(url) do
    hop(url, 0, opts)
  end

  @doc """
  Posts a JSON body to one URL under the same policy.

  A platform API call goes through here too, deliberately: the address check
  is what makes a destination's class the thing that decides, not who chose
  the URL. A `3xx` here is a refusal rather than a followed hop, since
  replaying a body that carries an API key at a destination the first one
  nominated is how a credential ends up somewhere nobody chose.

  Options are `get/2`'s, plus `:headers`.
  """
  @spec post(String.t(), term(), keyword()) :: {:ok, response()} | {:error, refusal()}
  def post(url, body, opts \\ []) when is_binary(url) do
    hop(url, 0, Keyword.merge(opts, method: :post, json: body))
  end

  @doc "The default hop budget, exported so a test asserts against it rather than restating it."
  @spec max_hops() :: pos_integer()
  def max_hops, do: @max_hops

  @doc "The default body cap in bytes."
  @spec max_bytes() :: pos_integer()
  def max_bytes, do: @max_bytes

  @doc """
  The cap on one linked stylesheet, in bytes.

  Lower than `max_bytes/0` and separate from it. A page capture passes it as
  `:max_bytes` for a stylesheet fetch, so the refusal that comes
  back is the ordinary `:response_too_large` naming this limit rather than a
  second vocabulary for the same fact.
  """
  @spec max_stylesheet_bytes() :: pos_integer()
  def max_stylesheet_bytes, do: @max_stylesheet_bytes

  @doc """
  The streaming collector every fetch installs, exposed so its timing can be
  graded.

  It halts on the chunk that crosses the limit, so bytes after it are never
  accumulated or received. A cap applied only to the finished body would have
  already accepted the transfer it was meant to refuse.
  """
  @spec collector(pos_integer()) :: (term(), term() -> term())
  def collector(limit), do: capped_collector(limit)

  defp hop(url, hops, opts) do
    budget = Keyword.get(opts, :max_hops, @max_hops)

    if hops > budget do
      {:error, %{kind: :too_many_redirects, hops: hops, url: url}}
    else
      # ⚠️ The address check re-runs on every hop: a `Location` is as
      # untrusted as the search result that started the chain.
      with {:ok, destination} <- Address.resolve(url, opts),
           {:ok, response} <- request(destination, url, opts) do
        follow(response, destination, hops, opts)
      end
    end
  end

  defp follow(%{status: status} = response, destination, hops, opts)
       when status >= 300 and status < 400 do
    case Keyword.get(opts, :method, :get) do
      :get -> redirect(response, destination, hops, opts)
      method -> {:error, %{kind: :redirect_on_write, url: response.url, method: method}}
    end
  end

  defp follow(response, _destination, _hops, _opts), do: {:ok, response}

  defp redirect(response, destination, hops, opts) do
    case location(response) do
      nil ->
        {:error, %{kind: :redirect_without_location, url: response.url}}

      location ->
        destination.uri
        |> URI.merge(location)
        |> URI.to_string()
        |> hop(hops + 1, opts)
    end
  end

  defp location(%{headers: headers}) do
    Enum.find_value(headers, fn {name, value} ->
      if String.downcase(to_string(name)) == "location", do: List.first(List.wrap(value))
    end)
  end

  defp request(destination, url, opts) do
    transport = Keyword.get(opts, :transport, &default_transport/1)
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    request = %{
      destination: destination,
      url: url,
      max_bytes: limit,
      method: Keyword.get(opts, :method, :get),
      headers: Keyword.get(opts, :headers, []),
      json: Keyword.get(opts, :json)
    }

    case transport.(request) do
      # ⚠️ A body that is not bytes is a REFUSAL, not a crash or a coercion:
      # everything downstream is typed on bytes. `decode_body: false` prevents
      # it; this clause reports it if that ever stops.
      {:ok, %{body: body}} when not is_binary(body) ->
        {:error, %{kind: :body_not_bytes, url: url, got: type_of(body)}}

      {:ok, %{status: status, headers: headers, body: body}} ->
        case decompress(body, headers, url) do
          {:ok, bytes} ->
            # ⚠️ Re-applied to the DECOMPRESSED bytes: `capped_collector/1` caps
            # the transfer but cannot see 200 KB of gzip expand to 40 MB.
            if byte_size(bytes) > limit do
              {:error, %{kind: :response_too_large, url: url, limit: limit}}
            else
              {:ok, %{url: url, status: status, headers: headers, body: bytes}}
            end

          {:error, refusal} ->
            {:error, refusal}
        end

      {:error, %{kind: _} = refusal} ->
        {:error, refusal}

      {:error, reason} ->
        {:error, %{kind: :transport_failed, url: url, reason: reason}}
    end
  end

  # ⚠️ `Req` gets the address as the URL host, and the hostname only as `Host:`
  # and Mint's `:hostname` (SNI); the name would re-resolve past the approval.
  #
  # ⚠️ `redirect: false`. This module follows redirects itself, through the
  # address check. Letting Req follow them is the defect described in the
  # moduledoc, and it is Req's default.
  defp default_transport(%{destination: destination, max_bytes: limit} = request) do
    address = to_string(:inet.ntoa(destination.address))
    %URI{} = uri = destination.uri

    url = %URI{
      uri
      | host: address,
        port: destination.port,
        scheme: to_string(destination.scheme)
    }

    [
      url: URI.to_string(url),
      method: Map.get(request, :method, :get),
      redirect: false,
      # ⚠️ A caller's own `host` is dropped, not merged: Req would send both
      # and let the server pick which approved site it serves.
      #
      # ⚠️ `identity`: Req never decompresses a body collected through `into:`
      # (see `decompress/3`).
      headers:
        without_host(Map.get(request, :headers, [])) ++
          [{"host", destination.host}, {"accept-encoding", "identity"}],
      max_retries: 0,
      receive_timeout: 15_000,
      # ⚠️ Req decodes JSON even with a collector installed, replacing the
      # bytes everything downstream is typed on with a decoded term.
      decode_body: false,
      connect_options: [
        hostname: destination.host,
        transport_opts: [server_name_indication: String.to_charlist(destination.host)]
      ],
      into: capped_collector(limit)
    ]
    |> maybe_json(Map.get(request, :json))
    |> Req.request()
    |> case do
      {:ok, %Req.Response{status: status, headers: headers, body: body}} when is_binary(body) ->
        {:ok, %{status: status, headers: headers, body: body}}

      {:ok, %Req.Response{status: status, headers: headers, body: body}} ->
        {:ok, %{status: status, headers: headers, body: IO.iodata_to_binary(List.wrap(body))}}

      {:error, %{__struct__: _} = reason} ->
        {:error, reason}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ⚠️ Req does NOT decompress a response collected through `into:`, so the
  # bytes are as they arrived. Compressed bytes in a `:string` column make
  # Postgres refuse the row with an error that never names compression.
  #
  # `default_transport/1` asks for `identity`; this is the second line for a
  # server that ignores it. An encoding we cannot undo is a refusal.
  defp decompress(body, headers, url) do
    case content_encoding(headers) do
      nil -> {:ok, body}
      "identity" -> {:ok, body}
      "gzip" -> gunzip(body, url)
      "x-gzip" -> gunzip(body, url)
      other -> {:error, %{kind: :unsupported_content_encoding, url: url, encoding: other}}
    end
  end

  defp gunzip(body, url) do
    {:ok, :zlib.gunzip(body)}
  rescue
    _error -> {:error, %{kind: :undecodable_body, url: url, encoding: "gzip"}}
  end

  defp content_encoding(headers) do
    Enum.find_value(headers, fn {name, value} ->
      if String.downcase(to_string(name)) == "content-encoding" do
        value |> List.wrap() |> List.first() |> to_string() |> String.trim() |> String.downcase()
      end
    end)
  end

  defp type_of(body) when is_map(body), do: :map
  defp type_of(body) when is_list(body), do: :list
  defp type_of(_body), do: :other

  defp without_host(headers) do
    Enum.reject(headers, fn {name, _value} -> String.downcase(to_string(name)) == "host" end)
  end

  defp maybe_json(options, nil), do: options
  defp maybe_json(options, body), do: Keyword.put(options, :json, body)

  # ⚠️ The cap is enforced while the bytes arrive, not after. A check on the
  # finished body has already accepted the transfer it was meant to refuse.
  defp capped_collector(limit) do
    fn {:data, data}, {req, resp} ->
      body = (resp.body || "") <> data

      if byte_size(body) > limit do
        {:halt, {req, %{resp | body: body}}}
      else
        {:cont, {req, %{resp | body: body}}}
      end
    end
  end
end
