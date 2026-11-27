defmodule Lagrange.Scope do
  @moduledoc """
  The unit of tenant context, the single currency of tenant identity.

  There is no ambient scope: no global, process-dictionary or default accessor.
  Every constructor resolves the tenant fresh through the configured
  `Lagrange.Scope.TenantSource`, and each web request, LiveView reconnect and job
  retry builds its own.

  A scope that can write always names an `active` tenant. A caller that only
  reads passes `access: :read` and gets a read-only scope for an `active` or a
  `suspended` tenant: any create, update or destroy under it is refused with
  `Lagrange.Scope.ReadOnly` (`platform/FR-246`). Failures are distinct values,
  so a caller can tell "no such tenant" from "suspended":

    * `:tenant_not_determinable` — nothing in the input identified a tenant
    * `:tenant_not_found` — the reference does not resolve
    * `:tenant_provisioning` — the store is not ready yet
    * `:tenant_suspended` — service is stopped for this tenant
    * `:tenant_offboarding` — the store is being torn down

  Pass it as `scope:` to any tenant-scoped call:

      MyApp.Catalog.list_things!(scope: scope)

  Omitting it raises `Ash.Error.Invalid` because the resource requires a
  tenant; that raise is the enforcement.
  """
  @moduledoc tier: :public

  use Boundary, check: [in: false, out: false]

  @type scope_error ::
          :tenant_not_determinable
          | :tenant_not_found
          | :tenant_provisioning
          | :tenant_suspended
          | :tenant_offboarding

  @type access :: :read | :write

  @type t :: %__MODULE__{
          tenant: struct(),
          actor: term(),
          context: map(),
          access: access(),
          tenant_state: Lagrange.Scope.TenantSource.state()
        }

  @enforce_keys [:tenant]
  defstruct [:tenant, :actor, context: %{}, access: :write, tenant_state: :active]

  @doc """
  Builds a scope for a tenant, given the tenant itself or its id.

  Returns `{:ok, scope}` only when the tenant is `active`; otherwise a
  `t:scope_error/0`. The tenant is always re-read, so a stale struct cannot
  resurrect a suspended tenant.

  Options: `actor:`, `context:`, and `access:`, `:write` by default. With
  `access: :read` a `suspended` tenant gets a scope too, and every write under
  that scope is refused (`platform/FR-246`).
  """
  @spec for_tenant(struct() | Ash.UUID.t() | String.t(), keyword()) ::
          {:ok, t()} | {:error, scope_error()}
  def for_tenant(tenant_or_id, opts \\ [])

  def for_tenant(%_{id: _} = tenant, opts) do
    # Re-read: the struct handed in may predate a suspension.
    for_tenant(tenant.id, opts)
  end

  def for_tenant(tenant_id, opts) when is_binary(tenant_id) do
    actor = Keyword.get(opts, :actor)
    context = Keyword.get(opts, :context, %{})
    access = Keyword.get(opts, :access, :write)

    source = tenant_source()

    case source.fetch(tenant_id) do
      {:ok, tenant} ->
        state = source.state(tenant)

        if serves?(access, state) do
          scope = %__MODULE__{
            tenant: tenant,
            actor: actor,
            context: context,
            access: access,
            tenant_state: state
          }

          emit(:built, %{tenant_id: tenant.id})
          {:ok, scope}
        else
          reason = state_error(state)
          emit(:refused, %{tenant_id: tenant.id, reason: reason})
          {:error, reason}
        end

      :error ->
        emit(:refused, %{tenant_id: tenant_id, reason: :tenant_not_found})
        {:error, :tenant_not_found}
    end
  end

  def for_tenant(_, _), do: {:error, :tenant_not_determinable}

  @doc """
  Builds a scope from a `Plug.Conn`.

  Reads a tenant id assigned by earlier routing, then the session. When neither
  names a tenant the result is `:tenant_not_determinable`; the tenant is never
  guessed.
  """
  @spec from_conn(Plug.Conn.t(), keyword()) :: {:ok, t()} | {:error, scope_error()}
  def from_conn(conn, opts \\ []) do
    case tenant_id_from_conn(conn) do
      nil -> {:error, :tenant_not_determinable}
      tenant_id -> for_tenant(tenant_id, put_actor(opts, conn))
    end
  end

  @doc """
  Builds a scope from a LiveView session.

  Called at `mount` and on every reconnect, so a tenant suspended while a
  socket was disconnected cannot be resumed into service.
  """
  @spec from_session(map(), keyword()) :: {:ok, t()} | {:error, scope_error()}
  def from_session(session, opts \\ []) when is_map(session) do
    case tenant_id_from_session(session) do
      nil -> {:error, :tenant_not_determinable}
      tenant_id -> for_tenant(tenant_id, opts)
    end
  end

  @doc """
  The tenant a session names, if it names one.

  Shared with callers that read it before a scope exists, so the session key
  is defined in one place.
  """
  @spec tenant_id_from_session(map()) :: Ash.UUID.t() | nil
  def tenant_id_from_session(session) when is_map(session) do
    session["tenant_id"] || session[:tenant_id]
  end

  @doc """
  Builds a scope from Oban job args.

  Every retry calls this again, so nothing carries over from a failed attempt.
  A job whose args name no tenant, or one that does not resolve, fails
  without executing.
  """
  @spec from_job_args(map(), keyword()) :: {:ok, t()} | {:error, scope_error()}
  def from_job_args(args, opts \\ []) when is_map(args) do
    case args["tenant_id"] || args[:tenant_id] do
      nil -> {:error, :tenant_not_determinable}
      tenant_id -> for_tenant(tenant_id, opts)
    end
  end

  @doc """
  The option list for a system site: one that holds a tenant id and no
  scope -- a worker, the recorder, a sweep.

  `tenant:` is what `multitenancy strategy :attribute` reads, `context:` is
  what the policies read, and `authorize?: false` says this is the platform
  acting, not a person. A site that holds a scope passes `scope: scope`
  instead.

  It does not build a scope: `for_tenant/2` re-reads the tenant and refuses a
  suspended one, and a system site must still be able to close a suspended
  tenant's work.

      iex> Lagrange.Scope.system_opts("t-1")
      [tenant: "t-1", context: %{tenant_id: "t-1"}, authorize?: false]
  """
  @spec system_opts(Ash.UUID.t() | String.t() | nil) :: keyword()
  def system_opts(tenant_id),
    do: [tenant: tenant_id, context: %{tenant_id: tenant_id}, authorize?: false]

  @doc """
  The tenant identifier this scope names. Useful for telemetry and job args.
  """
  @spec tenant_id(t()) :: Ash.UUID.t()
  def tenant_id(%__MODULE__{tenant: %{id: id}}), do: id

  defp tenant_source, do: Lagrange.Config.seam!(:lagrange_resource, :tenant_source)

  defp serves?(:write, state), do: state == :active
  defp serves?(:read, state), do: state in [:active, :suspended]

  defp state_error(:provisioning), do: :tenant_provisioning
  defp state_error(:suspended), do: :tenant_suspended
  defp state_error(:offboarding), do: :tenant_offboarding

  defp tenant_id_from_conn(%{assigns: %{tenant_id: tenant_id}}) when not is_nil(tenant_id),
    do: tenant_id

  defp tenant_id_from_conn(conn) do
    case conn do
      %{private: %{plug_session: %{"tenant_id" => tenant_id}}} -> tenant_id
      _ -> nil
    end
  end

  defp put_actor(opts, %{assigns: %{current_user: user}}) when not is_nil(user),
    do: Keyword.put_new(opts, :actor, user)

  defp put_actor(opts, _conn), do: opts

  # Telemetry for each success and each distinct refusal reason.
  defp emit(event, metadata) do
    :telemetry.execute([:lagrange, :tenancy, :scope, event], %{count: 1}, metadata)
  end

  defimpl Ash.Scope.ToOpts do
    def get_actor(%{actor: actor}), do: {:ok, actor}

    # The tenant struct: its `Ash.ToTenant` reduces it to the bare id every
    # `strategy :attribute` resource compares against. There are no
    # per-tenant schemas, so `tenant.schema_name` would fail to cast.
    def get_tenant(%{tenant: tenant}), do: {:ok, tenant}

    def get_context(%{tenant: tenant, context: context} = scope) do
      {:ok,
       Map.merge(context, %{
         tenant_id: tenant.id,
         access: scope.access,
         tenant_state: scope.tenant_state
       })}
    end

    # `:error` on purpose: the tracer is application env, so background work
    # without a scope is traced too.
    def get_tracer(_), do: :error
    def get_authorize?(_), do: :error
  end
end
