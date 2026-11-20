defmodule Lagrange.Hosting.Routing.SnapshotCapture do
  @moduledoc """
  Captures what an anonymous visitor gets from a running sandbox, as the
  environment's `Lagrange.Hosting.Routing.PageSnapshot` (`sandbox/FR-330`).

  Asks the sandbox's own address, never the public hostname, so the capture
  neither wakes it nor counts as a visit. It fetches `/` and the same-site
  pages, stylesheets, images and fonts that page links, one level deep and no
  scripts, with no cookie or credential sent. A response is kept only when it
  answered 200, set no cookie and is not `no-store` or `private`. The set is
  bounded by `snapshot_max_bytes` under `config :lagrange_hosting,
  Lagrange.Hosting.Web.ColdStart` (`0` turns the capture off) and by a
  10-second budget, and replaces the previous one in one transaction. A
  capture that fails keeps the previous set and never raises.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.Routing.RouteSource
  alias Lagrange.Hosting.SandboxRecord

  require Logger

  @budget_ms 10_000
  @default_max_bytes 5_000_000
  @max_links 100
  @origin "http://snapshot.invalid/"

  @doc "The byte bound of one environment's snapshot."
  @spec max_bytes() :: non_neg_integer()
  def max_bytes do
    :lagrange_hosting
    |> Lagrange.Config.get_env(Lagrange.Hosting.Web.ColdStart, [])
    |> Keyword.get(:snapshot_max_bytes, @default_max_bytes)
  end

  @doc "Captures the snapshot of the sandbox `sandbox_id` serves."
  @spec capture(String.t()) :: :ok | {:error, term()}
  def capture(sandbox_id) do
    with {:ok, max} <- enabled(),
         {:ok, record} <- running(sandbox_id),
         {:ok, pages} <- bounded(fn -> pages(RouteSource.upstream(record.address), max) end) do
      PageSnapshot.replace(
        record.environment_ref,
        record.owner_ref,
        pages
      )
    end
    |> tap(fn
      :ok -> :ok
      {:error, :off} -> :ok
      {:error, reason} -> Logger.info("snapshot: no capture of #{sandbox_id}: #{inspect(reason)}")
    end)
  rescue
    error -> {:error, error}
  end

  defp enabled do
    case max_bytes() do
      max when is_integer(max) and max > 0 -> {:ok, max}
      _off -> {:error, :off}
    end
  end

  defp running(sandbox_id) do
    case Ash.get(SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{address: address, environment_ref: ref} = record}
      when is_binary(address) and is_binary(ref) ->
        {:ok, record}

      {:ok, _no_address} ->
        {:error, :no_address}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp bounded(fun) do
    task =
      Task.async(fn ->
        try do
          fun.()
        rescue
          error -> {:error, error}
        catch
          kind, reason -> {:error, {kind, reason}}
        end
      end)

    case Task.yield(task, @budget_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, reason} -> {:error, reason}
      nil -> {:error, :timeout}
    end
  end

  defp pages(upstream, max) do
    deadline = System.monotonic_time(:millisecond) + @budget_ms

    case fetch(upstream, "/", deadline) do
      {:ok, home} when byte_size(home.body) <= max ->
        home.body
        |> linked(home.content_type)
        |> Enum.reduce_while({[home], byte_size(home.body)}, fn path, {kept, bytes} ->
          case fetch(upstream, path, deadline) do
            {:ok, page} when bytes + byte_size(page.body) <= max ->
              {:cont, {[page | kept], bytes + byte_size(page.body)}}

            {:error, :timeout} ->
              {:halt, {kept, bytes}}

            _skipped ->
              {:cont, {kept, bytes}}
          end
        end)
        |> then(fn {kept, _bytes} -> {:ok, Enum.reverse(kept)} end)

      {:ok, _too_big} ->
        {:error, :home_over_bound}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp fetch(upstream, path, deadline) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      {:error, :timeout}
    else
      "http://#{upstream}#{path}"
      |> Req.get(
        receive_timeout: remaining,
        connect_options: [timeout: remaining],
        retry: false,
        redirect: false,
        decode_body: false,
        compressed: false
      )
      |> kept(path)
    end
  end

  defp kept({:ok, %Req.Response{status: 200, body: body} = response}, path) do
    content_type = response |> Req.Response.get_header("content-type") |> List.first()
    cache = response |> Req.Response.get_header("cache-control") |> Enum.join(",")

    cond do
      Req.Response.get_header(response, "set-cookie") != [] -> {:error, :sets_cookie}
      cache =~ ~r/\b(no-store|private)\b/i -> {:error, :uncacheable}
      is_nil(content_type) or content_type =~ ~r/javascript|ecmascript/i -> {:error, :script}
      true -> {:ok, %{path: path, content_type: content_type, body: body}}
    end
  end

  defp kept({:ok, %Req.Response{status: status}}, _path), do: {:error, {:status, status}}
  defp kept({:error, reason}, _path), do: {:error, reason}

  defp linked(body, content_type) do
    if content_type =~ ~r/html/i do
      for [tag] <- Regex.scan(~r/<(?:a|link|img|source)\b[^>]*>/i, body),
          [_, href] <- Regex.scan(~r/\b(?:href|src)=["']([^"']+)["']/i, tag),
          path = same_site(href),
          path not in [nil, "/"],
          uniq: true do
        path
      end
      |> Enum.take(@max_links)
    else
      []
    end
  end

  defp same_site(href) do
    case URI.merge(URI.parse(@origin), String.trim(href)) do
      %URI{scheme: "http", host: "snapshot.invalid", path: path} when is_binary(path) -> path
      _elsewhere -> nil
    end
  rescue
    _malformed -> nil
  end
end
