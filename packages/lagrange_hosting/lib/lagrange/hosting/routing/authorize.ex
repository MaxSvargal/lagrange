defmodule Lagrange.Hosting.Routing.Authorize do
  @moduledoc """
  The certificate authorization decision.

  Fails closed on every path: every error, timeout, and unexpected shape
  returns `:lookup_failed`, never an authorization.

  An idle-stopped environment is authorized: its certificate completes the
  handshake that starts it.

  The decision is recorded but never returned -- the endpoint answers
  with a status code alone, so a prober cannot distinguish "unregistered"
  from "tenant suspended".

  `platform_host:` under `config :lagrange_hosting, Lagrange.Hosting.Routing` has no
  default; `config/runtime.exs` sets it from `PHX_HOST` in production.
  """
  require Logger

  alias Lagrange.Hosting.Routing.AuthorizationLedger
  alias Lagrange.Hosting.Routing.Derive
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Tenancy.Tenant

  @type decision ::
          :authorized
          | :unregistered
          | :tenant_inactive
          | :registration_uncertain
          | :lookup_failed
          | :paced

  @doc """
  Decides whether a certificate may be obtained for `hostname`.

  Returns one of `t:decision/0`. Records the outcome and emits telemetry
  regardless of which branch answers.
  """
  @spec authorize_hostname(String.t()) :: decision()
  def authorize_hostname(hostname) when is_binary(hostname) do
    normalized = Lagrange.Hosting.Routing.Changes.NormalizeHostname.normalize(hostname)

    {decision, registration} = decide(normalized)

    record(normalized, decision, registration)
    decision
  end

  def authorize_hostname(_other), do: :lookup_failed

  defp decide(hostname) do
    if configured_host?(hostname, :platform_host) or configured_host?(hostname, :admin_host) or
         gallery_host?(hostname) do
      {:authorized, nil}
    else
      decide_tenant(hostname)
    end
  rescue
    exception ->
      Logger.error("routing: authorization raised: #{Exception.message(exception)}")
      {:lookup_failed, nil}
  end

  # ⚠️ Compares against configuration, never the request, which would authorize
  # everything. Not paced: a paced refusal here takes the front door down.
  defp configured_host?(hostname, key) do
    case Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[key] do
      configured when is_binary(configured) and configured != "" ->
        Lagrange.Hosting.Routing.Changes.NormalizeHostname.normalize(configured) == hostname

      _ ->
        false
    end
  end

  defp gallery_host?(hostname) do
    case Derive.base_domain([]) do
      {:ok, base} -> "gallery." <> base == hostname
      {:error, _} -> false
    end
  end

  defp decide_tenant(hostname) do
    case Derive.tenant_id_from_frame_hostname(hostname) do
      {:ok, tenant_id} ->
        {frame_decision(tenant_id, hostname), nil}

      {:error, _reason} ->
        registration_decision(hostname)
    end
  end

  defp frame_decision(tenant_id, hostname) do
    case Ash.get(Tenant, tenant_id, authorize?: false, not_found_error?: false) do
      {:ok, %Tenant{state: :active}} -> paced(:authorized, hostname)
      {:ok, %Tenant{}} -> :tenant_inactive
      {:ok, nil} -> :unregistered
      {:error, _} -> :lookup_failed
    end
  end

  defp registration_decision(hostname) do
    case lookup(hostname) do
      {:ok, nil} ->
        {:unregistered, nil}

      {:ok, %DomainRegistration{status: status} = registration} when status != :active ->
        {:registration_uncertain, registration}

      {:ok, %DomainRegistration{} = registration} ->
        {paced(tenant_decision(registration), hostname), registration}

      :error ->
        {:lookup_failed, nil}
    end
  end

  defp paced(:authorized, hostname) do
    case Lagrange.Hosting.Routing.Pacing.check(hostname) do
      :ok -> :authorized
      {:error, :paced} -> :paced
    end
  end

  defp paced(decision, _hostname), do: decision

  defp tenant_decision(%DomainRegistration{tenant_id: tenant_id}) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      {:ok, %Tenant{state: :active}} -> :authorized
      {:ok, %Tenant{}} -> :tenant_inactive
      {:error, _} -> :lookup_failed
    end
  end

  defp lookup(hostname) do
    case Ash.read_one(
           Ash.Query.for_read(DomainRegistration, :by_hostname, %{hostname: hostname}),
           authorize?: false
         ) do
      {:ok, registration} ->
        {:ok, registration}

      {:error, error} ->
        Logger.error("routing: hostname lookup failed: #{inspect(error)}")
        :error
    end
  end

  defp record(hostname, decision, registration) do
    attrs = %{
      hostname: hostname,
      decision: if(decision == :authorized, do: :authorized, else: :refused),
      reason: decision,
      tenant_id: registration && registration.tenant_id,
      environment_id: registration && registration.environment_id,
      occurred_at: DateTime.utc_now()
    }

    emit(decision, attrs)

    AuthorizationLedger.record(attrs)
  end

  defp emit(decision, %{hostname: hostname, tenant_id: tenant_id}) do
    :telemetry.execute(
      [:lagrange, :routing, :authorization, decision],
      %{count: 1},
      %{hostname: hostname, tenant_id: tenant_id, reason: decision}
    )
  end
end
