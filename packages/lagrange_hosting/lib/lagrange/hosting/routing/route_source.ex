defmodule Lagrange.Hosting.Routing.RouteSource do
  @moduledoc """
  The routes the edge proxy should be holding.

  A hostname routes when both halves are true: an active registration points
  at an environment, and that environment's sandbox is recorded running with
  an address. Either half missing means no route. A route to a sandbox that
  is not running is worse than none: Caddy dials the address directly and
  fails at the edge, where the platform cannot start anything. With no route
  the request reaches the catch-all, which starts on demand.

  The crawler file is the one exception: an environment holding one
  (`Lagrange.Hosting.Routing.CrawlerFile`) whose sandbox is not running still gets a
  route that answers `/robots.txt` from the stored text, dials nothing, and
  matches only that path. Every other path still reaches the catch-all.

  Uses the registry's recorded `state` and `address`, not a live status call
  per hostname per run. The recorded value can lag, which is survivable in
  this direction only: a missing route sends the request to the catch-all,
  which starts the sandbox, and the next reconcile installs the route.

  The upstream is the sandbox's address as the proxy can reach it. A sandbox
  publishes on the platform host's loopback only, so the recorded address is
  `127.0.0.1:<port>`, which is false for a proxy in a container.
  `:sandbox_host` is the name by which the proxy reaches the platform host —
  unset by default, or `host.docker.internal` for the compose topology. It
  rewrites the host and never the port.

  Un-scoped and narrower than `HostResolution`: a reconcile has no tenant
  context by construction, and exposes only a hostname and a loopback
  address.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Hosting.Routing.CrawlerFile
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.Routing.Targets

  @doc """
  Every route that should currently be registered with the proxy.

  `Lagrange.Hosting.Routing.CaddyReconciler` is the only caller: it re-registers each one.

  A route carries `crawler_file` only when its environment holds one, so a
  hostname with no file is described exactly as it was before crawler files
  existed. A route with `upstream: nil` is the file-only route -- see
  "The crawler file is the one exception" in the moduledoc.
  """
  @spec routes() :: [
          %{
            required(:hostname) => String.t(),
            required(:upstream) => String.t() | nil,
            optional(:crawler_file) => String.t()
          }
        ]
  def routes do
    active_registrations()
    |> describe()
    |> Enum.reject(&is_nil/1)
  end

  @doc """
  `routes/0` for one environment's hostnames, with a hostname that should hold
  no route reported as `%{hostname: hostname}` rather than left out.

  Nothing writes from this: the edge is written whole from `routes/0`. This
  is the per-environment view of the same rule.
  """
  @spec routes_for(Ecto.UUID.t()) :: [map()]
  def routes_for(environment_id) do
    registrations = active_registrations(environment_id)

    Enum.zip_with(registrations, describe(registrations), fn registration, route ->
      route || %{hostname: registration.hostname}
    end)
  end

  defp describe([]), do: []

  defp describe(registrations) do
    environment_ids = Enum.map(registrations, & &1.environment_id)
    upstreams = Targets.upstreams(environment_ids)
    crawler_files = crawler_files_for(environment_ids)

    Enum.map(registrations, fn registration ->
      environment = to_string(registration.environment_id)

      route(
        registration.hostname,
        Map.get(upstreams, environment),
        Map.get(crawler_files, environment)
      )
    end)
  end

  # ⚠️ The proxy leg's condition does not move: an upstream only for a running
  # sandbox with an address. The file relaxes the both-halves rule for one path
  # and in one direction.
  defp route(hostname, address, nil) when is_binary(address),
    do: %{hostname: hostname, upstream: upstream(address)}

  defp route(hostname, address, crawler_file) when is_binary(address),
    do: %{hostname: hostname, upstream: upstream(address), crawler_file: crawler_file}

  defp route(hostname, nil, crawler_file) when is_binary(crawler_file),
    do: %{hostname: hostname, upstream: nil, crawler_file: crawler_file}

  defp route(_hostname, _address, _crawler_file), do: nil

  @doc """
  The address as the proxy dials it -- see the moduledoc on `:sandbox_host`.

  Public because a deployment that gets this wrong produces a route that looks
  correct in every log and reaches nothing, and the value is worth being able to
  ask for directly.
  """
  @spec upstream(String.t()) :: String.t()
  def upstream(address) do
    case sandbox_host() do
      nil ->
        address

      host ->
        # Split from the right: an IPv6 literal has colons of its own, and the
        # port is always the last of them.
        case String.split(address, ":") do
          [_only] -> address
          parts -> host <> ":" <> List.last(parts)
        end
    end
  end

  defp sandbox_host do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:sandbox_host)
  end

  defp active_registrations do
    DomainRegistration
    |> Ash.Query.filter(status == :active and is_nil(released_at))
    |> read_registrations()
  end

  defp active_registrations(environment_id) do
    DomainRegistration
    |> Ash.Query.filter(
      status == :active and is_nil(released_at) and environment_id == ^environment_id
    )
    |> read_registrations()
  end

  # A failed read raises rather than answering an empty list: "no
  # registrations" removes every tenant's route from the whole-set write.
  # "Could not read" ends the pass with nothing written; the reconciler turns
  # the raise into that error.
  defp read_registrations(query), do: Ash.read!(query, authorize?: false)

  # One read for every environment rather than one per registration, so a
  # reconcile does not slow down as the hostname count grows.
  #
  # ⚠️ A failed read raises, as `read_registrations/1` does: with the whole
  # set written in one step, "no files" would remove every file-only route.
  defp crawler_files_for(environment_ids) do
    CrawlerFile
    |> Ash.Query.for_read(:for_edge, %{environment_ids: Enum.uniq(environment_ids)})
    |> Ash.read!(authorize?: false)
    |> Map.new(&{to_string(&1.environment_id), &1.content})
  end
end
