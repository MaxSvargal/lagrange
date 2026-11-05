defmodule Lagrange.Hosting.Hosts do
  @moduledoc """
  The hosts outside the platform a run's application needs.

  `blocked/1` tells the planner what the running application was refused, so a
  follow-up run starts knowing it. `settle/2` turns the hosts the coder
  declared into grants. `revoke/3` removes a grant and remembers the host as
  revoked, so it is not granted again on request.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting.AdvisoryLock
  alias Lagrange.Hosting.HostRequest

  @doc "The reply keys `settle/2` reads (`agents/FR-295`)."
  @spec output_reads(atom()) :: [String.t()]
  def output_reads(:settle), do: ["hosts"]
  def output_reads(_hook), do: []

  @doc """
  The coder stage's effect. Each host the coder declared its code
  calls is one of three things:

    * refused for every environment (cloud metadata, loopback, a private
      address): logged against the run, and neither granted nor offered, since
      the person could not allow it anyway;
    * anything else: a `:declared` request carrying the coder's reason and
      the run, which grants the host as the agent's unless the person revoked
      it.

  ⚠️ Never gates the run. The pipeline moves on whatever happens here, so a
  write that fails is logged and the rest are still made.
  """
  @spec settle(map(), map()) :: :ok
  def settle(run, %{output: %{"hosts" => hosts}}) when is_list(hosts) do
    for declared <- hosts, {:ok, host, port, reason} <- [read(declared)] do
      settle_host(run, host, port, reason)
    end

    :ok
  end

  def settle(_run, _stage), do: :ok

  defp read(%{"host" => host, "port" => port} = declared)
       when is_binary(host) and host != "" and is_integer(port),
       do: {:ok, String.downcase(host), port, declared["reason"]}

  defp read(_malformed), do: :skip

  defp settle_host(run, host, port, reason) do
    case Lagrange.Hosting.KnownHosts.decide(host, port) do
      {:refuse, why} ->
        Logger.warning(
          "run #{run.id}: the coder declared #{host}:#{port}, which no application may " <>
            "reach (#{why}); not granted and not offered"
        )

      _grant_or_ask ->
        written(
          run,
          host,
          port,
          Lagrange.Hosting.record_host_request(
            %{
              project_ref: run.project_id,
              host: host,
              port: port,
              origin: :declared,
              reason: reason,
              run_ref: run.id,
              count: 1
            },
            authorize?: false
          )
        )
    end
  end

  defp written(_run, _host, _port, {:ok, _record}), do: :ok

  defp written(run, host, port, {:error, error}) do
    Logger.warning(
      "run #{run.id}: #{host}:#{port} could not be recorded: #{Exception.message(error)}"
    )
  end

  @doc "Whether a grant reaches a host and port (a nil port is every port)."
  @spec covers?(map(), %{host: String.t(), port: pos_integer() | nil}) :: boolean()
  def covers?(%{kind: :host, host: host, port: port}, %{host: host} = request),
    do: port in [nil, request.port]

  def covers?(_grant, _request), do: false

  @doc "Whether a project's requests fill `Lagrange.Hosting.HostRequest.cap/0`."
  @spec limit_reached?([%{state: atom()}]) :: boolean()
  def limit_reached?(requests),
    do: Enum.count(requests, &(&1.state != :dismissed)) >= HostRequest.cap()

  @doc """
  Removes one of a project's grants as `actor`, under the project's lock and
  in one transaction with the record that it was revoked: the grant's own
  host and port, and every request of that host it covered that no remaining
  grant covers, are dismissed. A grant already gone is `:ok`; a refused
  revoke changes nothing.
  """
  @spec revoke(String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def revoke(project_id, grant_id, opts) do
    AdvisoryLock.with_project(project_id, fn ->
      with {:ok, grants} <- Lagrange.Hosting.list_network_grants(project_id, opts),
           :ok <- forget(Enum.split_with(grants, &(&1.id == grant_id)), project_id, opts) do
        :ok
      else
        {:error, error} -> Ash.DataLayer.rollback(HostRequest, error)
      end
    end)
  end

  defp forget({[], _remaining}, _project_id, _opts), do: :ok

  defp forget({[grant], remaining}, project_id, opts) do
    with :ok <- Lagrange.Hosting.revoke_network_grant(grant, opts),
         {:ok, requests} <- Lagrange.Hosting.list_host_requests(project_id, opts) do
      ports =
        for request <- requests,
            request.state != :dismissed and covers?(grant, request),
            do: request.port

      [grant.port | ports]
      |> Enum.uniq()
      |> Enum.reject(fn port ->
        grant.kind != :host or Enum.any?(remaining, &covers?(&1, %{host: grant.host, port: port}))
      end)
      |> Enum.reduce_while(:ok, fn port, :ok ->
        %{project_ref: project_id, host: grant.host, port: port}
        |> Lagrange.Hosting.dismiss_host_request(opts)
        |> case do
          {:ok, _dismissed} -> {:cont, :ok}
          {:error, _refused} = error -> {:halt, error}
        end
      end)
    end
  end

  @doc """
  The planner's account of the hosts the project's application was refused or
  asked for and does not hold, one line per host with its count.
  """
  @spec blocked(map()) :: String.t()
  def blocked(%{project_id: project_id}) when is_binary(project_id) do
    case Lagrange.Hosting.open_host_requests(project_id, authorize?: false) do
      {:ok, [_ | _] = requests} -> instruction(requests)
      _none -> none()
    end
  end

  def blocked(_run), do: none()

  defp none, do: "(none -- the application has not been refused any host)"

  defp instruction(requests) do
    """
    #{Enum.map_join(requests, "\n", &line/1)}

    The person revoked these, or they could not be granted, so the
    application cannot reach them until the person allows them again in the
    project's settings. Do not plan work that depends on reaching them
    succeeding; plan for the refusal, and say in the plan which host is needed
    and why.\
    """
  end

  defp line(%{origin: :declared} = request),
    do: "- #{request.host}:#{request.port}, asked for: #{request.reason}"

  defp line(request),
    do: "- #{request.host}:#{request.port}, refused #{times(request.count)}"

  defp times(1), do: "once"
  defp times(count), do: "#{count} times"
end
