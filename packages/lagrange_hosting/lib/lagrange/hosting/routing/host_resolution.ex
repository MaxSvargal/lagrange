defmodule Lagrange.Hosting.Routing.HostResolution do
  @moduledoc """
  Which tenant owns a hostname, and whether it is serving.

  Asked from inside this application: by `LagrangeWeb.InternalEndpoint`'s
  `ask` gate before a certificate is issued, and by whatever handles
  cold-start ingress.

  No caching: a reassigned hostname must reach the new tenant with no
  window in which it still reaches the prior one. A stale entry here is
  a cross-tenant data breach rather than a correctness bug, so a cache
  would need invalidation provably atomic with the registration change.
  The indexed lookup makes one unnecessary: a committed reassignment is
  visible to the very next request.

  Un-scoped, like the `ask` endpoint: the hostname is what determines
  the tenant, so the read precedes any scope. Bounded to
  `hostname -> {tenant_id, environment_id}` with no tenant data
  reachable through it.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Tenancy.Tenant

  @doc """
  Resolves a hostname to `{:ok, %{tenant_id: id, environment_id: id}}`, or
  `{:error, :unknown_host | :tenant_inactive}`.

  Un-scoped by declared exception, and bounded: see the moduledoc.
  """
  @spec resolve(String.t()) ::
          {:ok, %{tenant_id: String.t(), environment_id: String.t()}}
          | {:error, :unknown_host | :tenant_inactive}
  def resolve(hostname) do
    case Routing.lookup_hostname(hostname) do
      {:ok, %DomainRegistration{status: :active} = registration} ->
        with_tenant_state(registration)

      # A `pending` or `releasing` registration does not route, reported
      # as unknown rather than as inactive: the tenant is not the
      # problem, and saying so would leak that the hostname is known.
      {:ok, %DomainRegistration{}} ->
        {:error, :unknown_host}

      {:ok, nil} ->
        {:error, :unknown_host}

      # Fail closed, same direction as `authorize_hostname/1`: serving a
      # request when the platform cannot determine whose it is would be
      # ambient tenant selection.
      {:error, _reason} ->
        {:error, :unknown_host}
    end
  end

  defp with_tenant_state(%DomainRegistration{} = registration) do
    case Ash.get(Tenant, registration.tenant_id, authorize?: false) do
      {:ok, %Tenant{state: :active}} ->
        {:ok, %{tenant_id: registration.tenant_id, environment_id: registration.environment_id}}

      {:ok, %Tenant{}} ->
        {:error, :tenant_inactive}

      {:error, _} ->
        {:error, :unknown_host}
    end
  end
end
