defmodule Lagrange.Tenancy do
  @moduledoc """
  Tenant identity and isolation — the contract every other platform feature builds on.

  Tenant context is passed explicitly, never ambiently: every tenant-scoped
  call takes a `scope:` built by `Lagrange.Scope`. Omitting it makes Ash raise
  `Ash.Error.Invalid`; that raise is the enforcement, not a bug to work around.

  Implements `Lagrange.Scope.TenantSource`, the only source `Lagrange.Scope` builds
  a scope from.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    boundary: [
      deps: [Lagrange.AdvisoryLock, Lagrange.Mailer, Lagrange.Platform.Config],
      dirty_xrefs: [Lagrange.Mailer.Identity]
    ]

  @behaviour Lagrange.Scope.TenantSource

  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Tenant

  @doc "Reads a tenant by id without authorization, for building a scope."
  @impl Lagrange.Scope.TenantSource
  def fetch(tenant_id) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      {:ok, tenant} -> {:ok, tenant}
      {:error, _} -> :error
    end
  end

  @impl Lagrange.Scope.TenantSource
  def state(%Tenant{state: state}), do: state

  @doc """
  PubSub topic carrying state changes for one tenant.

  How suspension reaches already-connected subscribers, such as LiveView
  sessions, which an action-time policy check alone would miss.
  """
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(tenant_id), do: "tenant:" <> to_string(tenant_id)

  @doc """
  How long a tenant may sit in `provisioning` before it is treated as failed.

  Read only by `Lagrange.Tenancy.Stranded`. It cannot be zero: the row is
  committed and then activated in a second step, and during that gap a healthy
  creation looks dead by age alone. Five minutes is far longer than
  provisioning takes. It is a second condition beside
  `provision_claim_seconds/0`, covering rows that never recorded a claim.
  """
  @provisioning_grace_seconds 300
  @spec provisioning_grace_seconds() :: pos_integer()
  def provisioning_grace_seconds, do: @provisioning_grace_seconds

  @doc """
  How long a provisioning claim stands before it is treated as abandoned.

  `Lagrange.Tenancy.Changes.HoldProvisionClaim` writes `now()` plus this into
  `provision_claim_expires_at` and clears it when the provisioning call
  returns, so the expiry matters only when the process died. Fifteen minutes
  frees a crashed provision's name quickly. A claim that runs out unreleased is
  reported by `stranded_tenants/1` as `:provision_claim_expired`.
  """
  @provision_claim_seconds 900
  @spec provision_claim_seconds() :: pos_integer()
  def provision_claim_seconds, do: @provision_claim_seconds

  @doc """
  How often `Lagrange.Tenancy.Workers.TenancyReconciler` sweeps, in minutes.

  A promise to a person, not a tuning knob:
  `Lagrange.Accounts.OrganizationCreation.Refused` tells the user roughly when a
  stranded name frees itself, using this number. It must match the crontab
  entry in `config/config.exs`, which it cannot read at compile time.
  """
  @stranded_sweep_minutes 15
  @spec stranded_sweep_minutes() :: pos_integer()
  def stranded_sweep_minutes, do: @stranded_sweep_minutes

  resources do
    resource Lagrange.Tenancy.Tenant do
      define(:provision_tenant, action: :provision, args: [:name])
      define(:provision_house_tenant, action: :provision_house)
      define(:rename_tenant, action: :rename, args: [:name])
      define(:activate_tenant, action: :activate)
      define(:suspend_tenant, action: :suspend, args: [:reason])
      define(:resume_tenant, action: :resume)
      define(:offboard_tenant, action: :offboard)
      define(:set_tenant_plan, action: :set_plan, args: [:plan])
      define(:derive_tenant_plan, action: :derive_plan)
      define(:override_tenant_plan, action: :override_plan, args: [:plan, :reason])
      define(:clear_tenant_plan_override, action: :clear_plan_override)
      define(:finalize_offboarding, action: :finalize_offboarding)
      define(:discard_stranded_tenant, action: :discard_stranded)
      define(:get_tenant, action: :read, get_by: [:id])
      define(:list_tenants, action: :read)
      define(:list_active_tenants, action: :active)
    end

    resource Lagrange.Tenancy.ExportRun do
      define(:request_export, action: :request, args: [:tenant_id])
      define(:get_export, action: :read, get_by: [:id])
    end

    resource(Lagrange.Tenancy.ExportDownload)
  end

  @doc """
  Reports tenant rows a failed provision left behind.

  Such a row cannot be entered, has no members, and holds its name for its
  founder through `unique_name`; nothing else looks for it. Conditions (a row can have both):

    * `:provisioning_did_not_finish`: still `:provisioning` past
      `provisioning_grace_seconds/0` and nothing is provisioning it
      (`Lagrange.Tenancy.Stranded`).
    * `:provision_claim_expired`: a claim ran out unreleased, so the
      provisioning process crashed or outlived `provision_claim_seconds/0`. In
      a healthy system this means the constant must move.

  Emits per-row telemetry with the conditions and state. Reports only: the
  reconciler destroys `:provisioning_did_not_finish` rows through
  `Lagrange.Tenancy.Tenant`'s `:discard_stranded`, which checks its own
  preconditions.
  """
  @spec stranded_tenants(keyword()) :: {:ok, [Lagrange.Tenancy.Tenant.t()]} | {:error, term()}
  def stranded_tenants(opts \\ []) do
    with {:ok, reports} <- stranded_tenant_reports(opts) do
      {:ok, Enum.map(reports, fn {tenant, _conditions} -> tenant end)}
    end
  end

  @doc """
  `stranded_tenants/1` with the conditions each row was reported for.

  The reconciler records these conditions so an operator can find what was
  detected after the row is destroyed, rather than re-deriving them later.

  Emits the same telemetry as `stranded_tenants/1`, which wraps it. Call one or
  the other per pass, never both, or each row is reported twice.
  """
  @spec stranded_tenant_reports(keyword()) ::
          {:ok, [{Lagrange.Tenancy.Tenant.t(), [atom()]}]} | {:error, term()}
  def stranded_tenant_reports(opts \\ []) do
    # Both conditions require `:provisioning`, so the database narrows to those
    # rows; the rule itself is still evaluated in Elixir.
    read = Keyword.put(operator_read(opts), :query, filter: [state: :provisioning])

    with {:ok, tenants} <- list_tenants(read) do
      stranded =
        tenants
        |> Enum.map(&{&1, conditions(&1)})
        |> Enum.reject(fn {_tenant, conditions} -> conditions == [] end)

      Enum.each(stranded, fn {tenant, conditions} ->
        :telemetry.execute(
          [:lagrange, :tenancy, :tenant_stranded],
          %{count: 1},
          %{
            tenant_id: tenant.id,
            state: tenant.state,
            inserted_at: tenant.inserted_at,
            conditions: conditions
          }
        )
      end)

      {:ok, stranded}
    end
  end

  # Recorded state only: no query beyond the tenant rows themselves.
  defp conditions(tenant) do
    []
    |> prepend_if(:provisioning_did_not_finish, Stranded.abandoned_provision?(tenant))
    |> prepend_if(:provision_claim_expired, Stranded.claim_expired_unreleased?(tenant))
  end

  defp prepend_if(list, _condition, false), do: list
  defp prepend_if(list, condition, true), do: [condition | list]

  # Reads every tenant row: a scoped read would only see organizations someone
  # is a member of, and wreckage has no members. Only `tenants` is read, never
  # a tenant's data.
  defp operator_read(opts), do: Keyword.put(opts, :authorize?, false)

  @doc """
  The archive's short-lived URL for an export link's `token`
  (`tenancy/FR-031`), for `:actor` when it was mailed to their address or they
  are a member of the organization, recording the download (`:actor`, `:ip`).
  A token that names no archive is `:not_found`; one whose link expired or
  whose archive was removed is `:expired`; nobody signed in is `:signed_out`,
  and anyone else `:refused`.
  """
  @spec download_export(String.t(), keyword()) ::
          {:ok, String.t()} | {:error, :not_found | :expired | :signed_out | :refused | term()}
  defdelegate download_export(token, opts \\ []), to: Lagrange.Tenancy.Export, as: :download

  @doc "The Oban crontab of this context's sweeps."
  @spec crontab() :: [{String.t(), module()}]
  def crontab,
    do: [
      {"*/15 * * * *", Lagrange.Tenancy.Workers.TenancyReconciler},
      {"17 3 * * *", Lagrange.Tenancy.Workers.ExpireExports}
    ]
end
