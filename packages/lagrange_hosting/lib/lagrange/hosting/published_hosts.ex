defmodule Lagrange.Hosting.PublishedHosts do
  @moduledoc """
  The active hostnames whose environment's latest deployment went live, the hosts
  `mix host.deploy` and `mix host.sites` request after a cutover (`deployment/FR-311`),
  and the start `mix host.sites --wake` asks for (`deployment/FR-314`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Routing.HostResolution
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Hosting.Routing.DomainRegistration

  @doc "Sorted hostnames; the deployment ids are UUIDv7, so the greatest is the latest."
  @spec hostnames() :: [String.t()]
  def hostnames do
    live =
      Deployment
      |> Ash.Query.distinct(:environment_ref)
      |> Ash.Query.sort(environment_ref: :asc, id: :desc)
      |> Ash.Query.select([:environment_ref, :state])
      |> Ash.read!(authorize?: false)
      |> Enum.filter(&(&1.state == :live))
      |> Enum.map(& &1.environment_ref)

    DomainRegistration
    |> Ash.Query.filter(status == :active and is_nil(released_at) and environment_id in ^live)
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.hostname)
    |> Enum.sort()
  end

  @doc "Requests a start for each of `hostnames` whose sandbox is recorded failed; returns those."
  @spec wake([String.t()]) :: [String.t()]
  def wake(hostnames) do
    for host <- hostnames,
        {:ok, %{environment_id: id}} <- [HostResolution.resolve(host)],
        failed?(id),
        {:ok, _job} <- [ColdStartWorker.request(id)],
        do: host
  end

  defp failed?(environment_id) do
    SandboxRecord
    |> Ash.Query.filter(environment_ref == ^to_string(environment_id) and state == :failed)
    |> Ash.exists?(authorize?: false)
  end
end
