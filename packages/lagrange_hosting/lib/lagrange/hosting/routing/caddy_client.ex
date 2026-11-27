defmodule Lagrange.Hosting.Routing.CaddyClient do
  @moduledoc """
  Writes the platform's runtime routes to the edge proxy's admin API.

  Both of the failures this module exists to avoid are silent: the admin
  API returns `200`, the route is present and correct, and the request
  still goes somewhere else.

  The admin API is reached over a unix socket, never a TCP port. Not a
  hardening preference -- a TCP admin bind is a cross-tenant compromise
  path, since the proxy must attach to a sandbox's network to reach its
  server, making any TCP listener it holds reachable from tenant code.
  The admin API is a full configuration-rewrite capability, so a tenant
  reaching it could point another tenant's hostname at itself.

  Caddy matches routes in order and stops at the first match, and the
  Caddyfile's catch-all is already in that list, so an appended route is
  never reached -- it would answer `200 OK` while the request still gets
  the catch-all's response. That is why the whole route set is replaced
  in one write: every platform route is a top-level route, `@id`
  `<product>-route-<host>`, and `replace_routes/2` writes the server back
  with the new set at the front in place of the old, so there is no
  instant in which a hostname kept across the write is unrouted.

  Routes stay top-level, never nested inside one subroute: Caddy's
  per-host metrics would count such a host as `_other`, so
  `Lagrange.Hosting.Routing.CaddyMetrics` would see no app's activity and idle-stop
  would stop apps in use.

  The set is replaced, never inserted beside the existing one: inserting
  at an index while a route with that `@id` already exists leaves two
  routes with one `@id`, and Caddy rejects the entire configuration with
  `400`, taking down routing for every tenant. The same rule is why
  `route_set/1` keeps every `@id` distinct.
  """
  @moduledoc tier: :public
  require Logger

  @server "srv0"
  @crawler_path "/robots.txt"
  @failed_header "X-Lagrange-Upstream-Failed"
  @old_failed_header "X-Axonn-Upstream-Failed"
  @stream_close_delay "1h"

  @doc """
  Replaces the platform's whole route set with `routes`, in one
  configuration write.

  Reads the server's configuration, puts `route_set/1` at the front,
  drops every other route in its `prefix/0` namespace, and writes the
  server back with one `POST`. Every route the platform did not install
  keeps its content and its order.

  One write, and a whole-server one, so there is no instant in which a
  hostname kept across the pass is unrouted: the old routes go in the
  same write that installs their replacement.

  A configuration equal to the one read is not written: the proxy resets its
  request counters on every write (`routing/FR-060`). `before_write:` is called
  once for a changed configuration, before the post. A function it returns is
  called after a successful post, never after a failed one.

  `routes` are `RouteSource.routes/0` maps. Returns how many were placed.
  """
  @spec replace_routes([map()], keyword()) :: {:ok, non_neg_integer()} | {:error, term()}
  def replace_routes(routes, opts \\ []) do
    path = "/config/apps/http/servers/#{server(opts)}"

    with {:ok, config} <- read_server(path, opts),
         :ok <- write_changed(path, config, place(config, routes, opts), opts) do
      {:ok, length(routes)}
    end
  end

  defp write_changed(_path, config, config, _opts), do: :ok

  defp write_changed(path, _config, placed, opts) do
    before_write = Keyword.get(opts, :before_write, fn -> nil end)
    after_write = before_write.()

    with :ok <- write_server(path, placed, opts) do
      if is_function(after_write, 0), do: after_write.()
      :ok
    end
  end

  @doc """
  `config` with the platform's routes replaced by `routes`, and its error
  route replaced by one that sends a failed dial to a routed hostname to the
  platform, marked `X-Lagrange-Upstream-Failed` (`routing/FR-058`). A response
  the sandbox sent is never an error, so it never reaches that route.

  The platform's upstreams are `platform_upstreams:`, else the config's;
  with none, no error route is written.
  """
  @spec place(map(), [map()], keyword()) :: map()
  def place(config, routes, opts \\ []) do
    existing = Map.get(config, "routes") || []

    config
    |> Map.put("routes", route_set(routes) ++ Enum.reject(existing, &platform_route?/1))
    |> place_fallback(routes, platform_upstreams(opts))
  end

  defp place_fallback(config, routes, upstreams) do
    others =
      config
      |> get_in(["errors", "routes"])
      |> List.wrap()
      |> Enum.reject(&platform_route?/1)

    hosts =
      for %{hostname: hostname} = route <- Enum.uniq_by(routes, & &1.hostname),
          is_binary(Map.get(route, :upstream)),
          do: hostname

    hosts = Enum.sort(hosts)

    fallback =
      if hosts != [] and upstreams != [], do: [fallback_route(hosts, upstreams)], else: []

    case {fallback ++ others, Map.has_key?(config, "errors")} do
      {[], false} ->
        config

      {placed, _} ->
        Map.update(config, "errors", %{"routes" => placed}, &Map.put(&1, "routes", placed))
    end
  end

  defp fallback_route(hosts, upstreams) do
    %{
      "@id" => prefix() <> "upstream-failed",
      "match" => [%{"host" => hosts}],
      "handle" => [
        %{
          "handler" => "reverse_proxy",
          "upstreams" => Enum.map(upstreams, &%{"dial" => &1}),
          "stream_close_delay" => @stream_close_delay,
          "headers" => %{
            "request" => %{"set" => %{@failed_header => ["{http.error.status_code}"]}}
          },
          "load_balancing" => %{
            "selection_policy" => %{"policy" => "first"},
            "try_duration" => "30s",
            "try_interval" => "250ms"
          },
          "health_checks" => %{
            "active" => %{"uri" => "/_lagrange/serving", "interval" => "1s", "timeout" => "1s"}
          }
        }
      ],
      "terminal" => true
    }
  end

  defp platform_upstreams(opts) do
    Keyword.get(opts, :platform_upstreams) ||
      Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:platform_upstreams] || []
  end

  @doc """
  The platform's top-level routes: `route_config/4`'s objects for each
  hostname, with its `route_id/1`, in `routes`' order. Exposed for testing.

  A crawler file plus an upstream is two routes, crawler leg first
  (`-crawler` id), so crawler hits are not activity.

  A host none of them matches falls through to the Caddyfile's routes,
  which is how the product's cold-start plug behind the catch-all is
  reached. Every `@id` must be distinct, or Caddy rejects the whole
  write: one entry per hostname (the first kept), and a numeric suffix
  where two hostnames map to one `route_id/1` (`a-b.example` and
  `a.b.example`). Hostnames are written in order, so a source read in
  another order writes nothing new (`routing/FR-060/S4`).
  """
  @spec route_set([map()]) :: [map()]
  def route_set(routes) do
    routes
    |> Enum.uniq_by(& &1.hostname)
    |> Enum.sort_by(& &1.hostname)
    |> Enum.flat_map(&legs/1)
    |> Enum.map_reduce(MapSet.new(), fn {base, hostname, upstream, crawler_file}, taken ->
      id = distinct_id(base, taken, 1)
      {route_config(id, hostname, upstream, crawler_file), MapSet.put(taken, id)}
    end)
    |> elem(0)
  end

  defp legs(%{hostname: hostname} = route) do
    base = route_id(hostname)

    case {Map.get(route, :upstream), Map.get(route, :crawler_file)} do
      {upstream, crawler_file} when is_binary(upstream) and is_binary(crawler_file) ->
        [{base <> "-crawler", hostname, nil, crawler_file}, {base, hostname, upstream, nil}]

      {upstream, crawler_file} ->
        [{base, hostname, upstream, crawler_file}]
    end
  end

  defp distinct_id(base, taken, n) do
    id = if n == 1, do: base, else: "#{base}-#{n}"
    if MapSet.member?(taken, id), do: distinct_id(base, taken, n + 1), else: id
  end

  defp platform_route?(%{"@id" => id}) when is_binary(id), do: String.starts_with?(id, prefix())
  defp platform_route?(_route), do: false

  # The namespace this release writes in: every route and error route whose `@id` starts
  # with the product's name and `-` (`deployment/FR-237`). A tenant name holds no `-`, so
  # one tenant's namespace never starts another's, and every route outside it is the host's.
  @doc false
  @spec prefix() :: String.t()
  def prefix, do: Lagrange.Config.product_slug() <> "-"

  defp read_server(path, opts) do
    case request(:get, path, nil, opts) do
      {:ok, 200, body} ->
        case Jason.decode(body) do
          {:ok, config} when is_map(config) -> {:ok, config}
          _other -> {:error, {:read_failed, 200, body}}
        end

      {:ok, status, body} ->
        {:error, {:read_failed, status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp write_server(path, config, opts) do
    case request(:post, path, config, opts) do
      {:ok, status, _body} when status in 200..299 ->
        :ok

      {:ok, status, body} ->
        Logger.error("caddy: route set write failed: #{status} #{body}")
        {:error, {:write_failed, status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  The admin API's Prometheus exposition text, as one binary.

  The same socket and the same `request/4`. The platform is deliberately
  not on the tenant data path, so the proxy is the only component that
  observes a served request, and asking it over the socket that is
  already open is the cheapest way to learn a hostname is in use.

  Returns the body verbatim; `Lagrange.Hosting.Routing.CaddyMetrics` decides what it
  says. Reading and parsing are separate so that an unreachable proxy and
  an unparseable answer stay distinguishable -- both fail safe, and an
  operator needs to know which happened.
  """
  @spec metrics(keyword()) :: {:ok, String.t()} | {:error, term()}
  def metrics(opts \\ []) do
    case request(:get, "/metrics", nil, opts) do
      {:ok, status, body} when status in 200..299 -> {:ok, body}
      {:ok, status, body} -> {:error, {:metrics_failed, status, body}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The deterministic `@id` for a hostname's route."
  @spec route_id(String.t()) :: String.t()
  def route_id(hostname), do: prefix() <> "route-" <> String.replace(hostname, ".", "-")

  @doc "The request header, lowercased, the edge marks a failed dial with."
  @spec failed_header() :: String.t()
  def failed_header, do: String.downcase(@failed_header)

  @doc "The failed-dial headers a route reads, the new and the one a route placed before the rename writes."
  @spec failed_headers() :: [String.t()]
  def failed_headers, do: Enum.map([@failed_header, @old_failed_header], &String.downcase/1)

  @doc "The path the crawler leg answers."
  @spec crawler_path() :: String.t()
  def crawler_path, do: @crawler_path

  @doc """
  The route object Caddy is asked to install. Exposed for testing.

  With no `crawler_file` it is one `reverse_proxy` leg.

  A file and an upstream raises: that hostname is two routes, crawler leg
  first, which `route_set/1` places. A proxy route placed ahead of it
  would take `/robots.txt` too, and the proxy would never serve the file.

  With a file and no upstream -- a registration whose sandbox is not
  running -- it is the crawler leg alone, and its `match` names the
  crawler path as well as the host. That narrow match is the whole
  safety of it: every other path on the hostname still falls through to
  the product's cold-start plug, which starts the sandbox.

  Both nil raises: a route matching a hostname with nothing to dial for
  any path is a 502-at-the-edge failure.
  """
  @spec route_config(String.t(), String.t(), String.t() | nil, String.t() | nil) :: map()
  def route_config(id, hostname, upstream, crawler_file \\ nil)

  def route_config(_id, hostname, nil, nil) do
    raise ArgumentError,
          "a route for #{hostname} needs an upstream or a crawler file; " <>
            "with neither it would match the hostname and dial nothing"
  end

  def route_config(id, hostname, upstream, nil) do
    %{
      "@id" => id,
      "match" => [%{"host" => [hostname]}],
      "handle" => [proxy_handler(upstream)],
      # Stop after this route. Without it a later matching route could also run.
      "terminal" => true
    }
  end

  def route_config(id, hostname, nil, crawler_file) do
    %{
      "@id" => id,
      "match" => [%{"host" => [hostname], "path" => [@crawler_path]}],
      "handle" => [crawler_handler(crawler_file)],
      "terminal" => true
    }
  end

  def route_config(_id, hostname, _upstream, _crawler_file) do
    raise ArgumentError,
          "#{hostname} has an upstream and a crawler file: that is two routes, " <>
            "the crawler leg first, which route_set/1 builds"
  end

  defp proxy_handler(upstream) do
    %{
      "handler" => "reverse_proxy",
      "upstreams" => [%{"dial" => upstream}],
      "stream_close_delay" => @stream_close_delay
    }
  end

  # `static_response` is also the handler label `Lagrange.Hosting.Routing.CaddyMetrics`
  # excludes from a host's activity: a request the edge answered from this text
  # reached no sandbox and must not keep one running.
  defp crawler_handler(crawler_file) do
    %{
      "handler" => "static_response",
      "status_code" => 200,
      "headers" => %{"Content-Type" => ["text/plain; charset=utf-8"]},
      "body" => crawler_file
    }
  end

  defp request(method, path, body, opts) do
    headers = if body, do: [{"content-type", "application/json"}], else: []
    encoded = if body, do: Jason.encode!(body), else: ""

    # ⚠️ `:unix_socket` is a `Finch.build/5` option, not a URL scheme:
    # `http+unix://` is valid only as a pool key and raises in `build/5`.
    #
    # The host in the URL is never resolved: the socket path is the
    # transport, which keeps the admin API off the network entirely.
    method
    |> Finch.build("http://caddy-admin" <> path, headers, encoded, unix_socket: socket_path(opts))
    |> Finch.request(finch_name(opts), receive_timeout: timeout(opts))
    |> case do
      {:ok, %Finch.Response{status: status, body: body}} -> {:ok, status, body}
      {:error, reason} -> {:error, {:admin_api_unreachable, reason}}
    end
  end

  @doc """
  The admin-API URL for a path. The authority is a placeholder that is never
  resolved -- see `request/4` on why the socket is an option, not a scheme.
  """
  @spec admin_url(String.t(), keyword()) :: String.t()
  def admin_url(path, _opts \\ []), do: "http://caddy-admin" <> path

  @doc "The unix socket the admin API is reached over. Never a TCP address."
  @spec admin_socket(keyword()) :: String.t()
  def admin_socket(opts \\ []), do: socket_path(opts)

  defp socket_path(opts) do
    Keyword.get(opts, :admin_socket) ||
      Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:admin_socket] ||
      "/run/caddy-admin/admin.sock"
  end

  defp finch_name(opts), do: Keyword.get(opts, :finch, Lagrange.Hosting.Routing.CaddyFinch)
  defp server(opts), do: Keyword.get(opts, :server, @server)
  defp timeout(opts), do: Keyword.get(opts, :timeout, 5_000)
end
