defmodule Lagrange.Hosting.Routing.Authorize do
  @moduledoc """
  The certificate authorization decision.

  This is the abuse-facing surface: on-demand TLS means any domain
  pointed at the platform triggers a certificate request, and a non-2xx
  from the `ask` endpoint aborts the handshake before any request reaches
  the external authority. Without it the platform is an open relay to
  that authority, which is why the gate is built before the routing it
  authorizes.

  Fails closed on every path: every error, timeout, and unexpected shape
  returns `:lookup_failed`, never an authorization. The `rescue` below is
  load-bearing rather than defensive, so the refusal stays explicit
  instead of depending on an unhandled exception happening to surface as
  a non-2xx status.

  An idle-stopped environment is authorized: refusing one would break the
  first HTTPS connection to every on-demand environment, since the
  certificate is needed to complete the handshake that triggers the
  start. A stopped environment is the normal state before a visitor
  arrives, not an error.

  The decision is recorded but never returned -- the endpoint answers
  with a status code alone, so a prober cannot distinguish "unregistered"
  from "tenant suspended".

  `platform_host:` under `config :lagrange_hosting, Lagrange.Hosting.Routing` has no default: a
  default would authorize certificate requests for a name this deployment
  does not serve. `config/runtime.exs` sets it from `PHX_HOST` in
  production, the same value the endpoint is served on.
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

  # A non-binary hostname cannot have come from a well-formed proxy request.
  # Refused rather than raising: this is called from the handshake path.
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
      # See the moduledoc: explicit rather than relying on a 500 being non-2xx.
      # This sits here rather than on either branch, so the frame branch and the
      # registration branch fail closed on the same terms.
      Logger.error("routing: authorization raised: #{Exception.message(exception)}")
      {:lookup_failed, nil}
  end

  # The platform's own hostname or the admin app's, never anything
  # derived from a tenant: `https://example.com/` has no registration row,
  # so without this branch the front door answers `:unregistered` and
  # the TLS handshake fails. `:admin_host` is set only where the admin
  # endpoint runs, so no certificate is issued for a name nothing serves.
  #
  # Not paced: one fixed name costs at most one issuance, and a paced
  # refusal here takes the front door down during a cold start's burst.
  #
  # Compares against configuration, never the request, which would
  # authorize everything.
  defp configured_host?(hostname, key) do
    case Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[key] do
      configured when is_binary(configured) and configured != "" ->
        Lagrange.Hosting.Routing.Changes.NormalizeHostname.normalize(configured) == hostname

      _ ->
        false
    end
  end

  # The gallery's origin, `gallery.<base domain>`. One fixed name derived
  # from configuration, like the platform host above, and not paced for
  # the same reason. `gallery` is a reserved label, so no tenant can
  # register it.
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

      # Not a frame hostname -- including when no `:base_domain` is
      # configured, in which case no frame hostname exists to answer for.
      {:error, _reason} ->
        registration_decision(hostname)
    end
  end

  # A frame hostname is not a `DomainRegistration`: it points at the
  # platform's own frame endpoint rather than at a sandbox, so there is
  # no row to read and the tenant's state is the whole decision.
  #
  # `:unregistered` for an id naming no tenant reuses the atom the
  # registration path uses for the same fact -- this is not a hostname
  # the platform serves -- since the endpoint returns a status alone and
  # a prober must not tell it apart from `:tenant_inactive`.
  defp frame_decision(tenant_id, hostname) do
    case Ash.get(Tenant, tenant_id, authorize?: false, not_found_error?: false) do
      # The tenant's state is consulted, the environment's run state is
      # not. A frame hostname has no environment behind it at all.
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
        # `pending` and `releasing` are both mid-change. Authorizing
        # during a release would obtain a certificate for a domain the
        # platform is giving up.
        {:registration_uncertain, registration}

      {:ok, %DomainRegistration{} = registration} ->
        {paced(tenant_decision(registration), hostname), registration}

      :error ->
        {:lookup_failed, nil}
    end
  end

  # Pacing applies only to a decision that would otherwise authorize: refusals
  # cost the authority nothing, so consuming window against them would let an
  # attacker exhaust it with hostnames that were never going to be issued.
  defp paced(:authorized, hostname) do
    case Lagrange.Hosting.Routing.Pacing.check(hostname) do
      :ok -> :authorized
      {:error, :paced} -> :paced
    end
  end

  defp paced(decision, _hostname), do: decision

  defp tenant_decision(%DomainRegistration{tenant_id: tenant_id}) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      # The environment's own run state is deliberately not consulted.
      # An idle-stopped environment is startable on demand, and the
      # certificate is what the visitor needs to reach it.
      {:ok, %Tenant{state: :active}} -> :authorized
      {:ok, %Tenant{}} -> :tenant_inactive
      {:error, _} -> :lookup_failed
    end
  end

  # Un-scoped and un-authorized by design: the hostname is what
  # determines the tenant, so this read necessarily precedes having one.
  # Bounded to `hostname -> {tenant_id, environment_id, status}`.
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

    # Counted in memory and flushed on a window, not written per
    # handshake. A failed write must not change the decision --
    # `AuthorizationLedger.record/1` answers `:ok` on every path and logs.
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
