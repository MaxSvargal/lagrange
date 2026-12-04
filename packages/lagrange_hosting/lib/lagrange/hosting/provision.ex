defmodule Lagrange.Hosting.Provision do
  @moduledoc """
  Provisioning as a saga, so a failure anywhere leaves nothing behind.

  Reactor runs each completed step's compensation whenever a later step fails, and
  every `undo` is idempotent: `Lagrange.Hosting.DataStore.destroy/1` returns `:ok`
  for a missing database, and the mechanism's `destroy/1` must do the same. A host
  that dies mid-provision is covered by `Lagrange.Hosting.Reconcile`, when the host
  schedules it.

  An operation record is written on every path, failures included.

  ## Configuration

  `:sandbox_limits` is sized for the smallest host: three concurrent sandboxes fit
  beside the platform's BEAM. `disk_quota_mb` is recorded, not enforced.

  `:sandbox_service_ports` is empty by default, and `service_port/1` still
  publishes 4000 for Docker- and BEAM-backed stacks.

  ⚠️ With no `base_domain` under `config :lagrange_hosting, Lagrange.Hosting.Routing`, the
  `:derived_address` step answers `{:ok, :skipped}` and logs nothing.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.Spec

  require Logger

  # Ash's error classes, each wrapping the errors it collected.
  @ash_error_classes [
    Ash.Error.Invalid,
    Ash.Error.Forbidden,
    Ash.Error.Framework,
    Ash.Error.Unknown
  ]

  @doc """
  Provisions a sandbox for `environment`, returning the registry row.

  `opts` accepts `:actor` and `:timeout_ms`.

  ## One failure is normalised on the way out, and only one

  ⚠️ A refused network allowlist leaves as
  `{:error, {:network_allowlist_refused, refusal}}`, `refusal` being
  `ExSandbox.Egress.Allowlist`'s own refusal term (see `allowlist_refusal/1`).

  Every other failure is `Reactor.run/4`'s value verbatim. This one is the
  caller's own configuration, refused by name, so it is unwrapped to reach
  the person who wrote the entry; a crashed mechanism stays opaque.
  """
  @spec run(map(), keyword()) :: {:ok, struct()} | {:error, term()}
  def run(environment, opts \\ []) do
    started_at = System.monotonic_time(:millisecond)

    inputs = %{
      environment: environment,
      sandbox_id: Ash.UUID.generate(),
      actor: Keyword.get(opts, :actor)
    }

    result =
      __MODULE__.Saga
      |> Reactor.run(inputs, %{}, async?: false)
      |> surface_allowlist_refusal()

    record_operation(environment, result, System.monotonic_time(:millisecond) - started_at)

    result
  end

  defp surface_allowlist_refusal({:error, reason} = error) do
    case allowlist_refusal(reason) do
      nil -> error
      refusal -> {:error, {:network_allowlist_refused, refusal}}
    end
  end

  defp surface_allowlist_refusal(result), do: result

  @doc """
  Opens the mechanism's compute for an environment's sandbox: the provisioning
  saga's fourth step, and `Lagrange.Hosting.Recompute`'s rebuild of a sandbox
  opened with a port or image its stack no longer has.

  Answers `{:ok, %{mechanism: module, sandbox: provisioned}}`. One function
  for both, so the allowlist, the uid check and the port and image a rebuilt
  sandbox gets cannot drift from a fresh one's.

  The workspace is derived here; the saga passes the path its `:record` step
  already derived to `provision_compute/4` instead. It is created after
  placement, where placement put its home (`Spec.ensure_workspace/2`). A
  workspace that cannot be created is logged and the sandbox opens without
  it, as one with no storage root does.
  """
  @spec provision_compute(map(), String.t(), String.t() | nil) ::
          {:ok, %{mechanism: module(), sandbox: ExSandbox.Sandbox.t()}} | {:error, term()}
  def provision_compute(environment, sandbox_id, data_store_ref) do
    provision_compute(environment, sandbox_id, data_store_ref, workspace_path(environment))
  end

  @doc false
  @spec provision_compute(map(), String.t(), String.t() | nil, String.t() | nil) ::
          {:ok, %{mechanism: module(), sandbox: ExSandbox.Sandbox.t()}} | {:error, term()}
  def provision_compute(environment, sandbox_id, data_store_ref, workspace_path) do
    # ⚠️ The uid check and the allowlist run before anything exists, and the host's
    # own addresses are discovered here, never configured: without them `parse/2`'s
    # `:host_alias` refusal never fires.
    with {:ok, mechanism} <-
           Lagrange.Hosting.Registry.fetch(Map.fetch!(environment, :target_stack)),
         :ok <-
           Lagrange.Hosting.ImageUser.check(Lagrange.Hosting.Provision.template_ref(environment)),
         {:ok, allowlist} <-
           Lagrange.Hosting.Egress.parse(Lagrange.Hosting.Egress.allowed_for(environment)) do
      limits = Lagrange.Hosting.Provision.limits(environment)

      sandbox = %ExSandbox.Sandbox{
        id: sandbox_id,
        owner_ref: Map.fetch!(environment, :owner_ref),
        template_ref: Lagrange.Hosting.Provision.template_ref(environment),
        user:
          environment
          |> Lagrange.Hosting.Provision.template_ref()
          |> Lagrange.Hosting.ImageUser.container_user(),
        cpu_limit: limits.cpu_limit,
        memory_limit_mb: limits.memory_limit_mb,
        disk_quota_mb: limits.disk_quota_mb,
        service_port: Lagrange.Hosting.Provision.service_port(environment),
        extra_service_ports:
          environment
          |> Lagrange.Hosting.Provision.service_port()
          |> Lagrange.Hosting.Slots.extra_ports(),
        workspace_path: workspace_path,
        # ⚠️ Travels in `context`, like `data_store_ref`: `ExSandbox.Sandbox`
        # carries only what every mechanism needs.
        context: %{"data_store_ref" => data_store_ref, network_allowlist: allowlist}
      }

      with {:ok, placed} <- Lagrange.Hosting.Beam.Placements.place(mechanism, sandbox),
           {:ok, provisioned} <-
             provision_placed(mechanism, with_workspace(placed, Map.fetch!(environment, :id))) do
        {:ok, %{mechanism: mechanism, sandbox: provisioned}}
      end
    end
  end

  defp with_workspace(sandbox, environment_id) do
    case Spec.ensure_workspace(sandbox, environment_id) do
      {:ok, sandbox} ->
        sandbox

      {:error, reason} ->
        Logger.warning(
          "sandbox #{sandbox.id}: opens without its workspace #{sandbox.workspace_path}: " <>
            inspect(reason)
        )

        %{sandbox | workspace_path: nil}
    end
  end

  defp provision_placed(mechanism, sandbox) do
    with {:error, _reason} = error <- ExSandbox.provision(mechanism, sandbox) do
      Lagrange.Hosting.Beam.Placements.release(mechanism, sandbox.id, sandbox.memory_limit_mb)
      error
    end
  end

  @doc """
  The allowlist refusal buried inside `reason`, or `nil` if there is none.

  ## Why this is a search rather than a pattern match

  `ExSandbox.Egress.Allowlist.parse/2` returns its refusal to a **Reactor
  step**, and Reactor wraps whatever a step returns in a
  `Reactor.Error.Invalid` carrying a `RunStepError` whose `:error` key holds
  the original term.

  ⚠️ **The nesting is Reactor's, so this walks it rather than asserting it.**
  Matching the exact struct shape would be exact today and silently stop
  matching on a Reactor upgrade or a retried step, falling back to the
  generic sentence this function exists to avoid. A recursive walk over
  `:errors`/`:error` keys has no such shape dependency.

  Public because the web layer's refusal message and this module's own audit
  record must find the *same* refusal in the *same* term.
  """
  @spec allowlist_refusal(term()) :: ExSandbox.Egress.Allowlist.error() | nil
  def allowlist_refusal({:refused_entries, entries} = refusal) when is_list(entries),
    do: refusal

  def allowlist_refusal({:invalid_entries, entries} = refusal) when is_list(entries),
    do: refusal

  def allowlist_refusal({:network_allowlist_refused, refusal}), do: allowlist_refusal(refusal)

  def allowlist_refusal({:sandbox_unavailable, reason}), do: allowlist_refusal(reason)

  def allowlist_refusal({:error, reason}), do: allowlist_refusal(reason)

  def allowlist_refusal(%{errors: errors}) when is_list(errors),
    do: Enum.find_value(errors, &allowlist_refusal/1)

  def allowlist_refusal(%{error: error}), do: allowlist_refusal(error)

  def allowlist_refusal(errors) when is_list(errors),
    do: Enum.find_value(errors, &allowlist_refusal/1)

  def allowlist_refusal(_other), do: nil

  defp record_operation(environment, result, duration_ms) do
    attribution = %{
      owner_ref: Map.get(environment, :owner_ref) || "unknown",
      project_ref: to_ref(Map.get(environment, :project_id)),
      environment_ref: to_ref(Map.get(environment, :id)),
      duration_ms: duration_ms,
      occurred_at: DateTime.utc_now()
    }

    attribution =
      case result do
        {:ok, sandbox} -> Map.put(attribution, :sandbox_ref, to_ref(Map.get(sandbox, :id)))
        {:error, _reason} -> attribution
      end

    OperationLog.record(:provision, attribution, result, &classify/1)
  end

  @doc """
  Maps a failure onto a closed set of causes.

  Public so the conformance suite and the destroy saga classify identically:
  two classifiers drift, and the drift shows up as the same failure reported
  under different causes depending on which path reached it.
  """
  @spec classify(term()) :: {atom(), String.t()}
  def classify(reason) do
    flat = inspect(reason, limit: :infinity, printable_limit: :infinity)
    shaped = shaped_cause(reason)

    cond do
      # ⚠️ Before every string match below: a refused entry holds operator text
      # (`timeout.example.com:443`), so this cause is read from the term's shape.
      refusal = allowlist_refusal(reason) ->
        # ⚠️ `:mechanism_error` though nothing in the mechanism failed: the
        # closed set has no configuration cause, so the detail carries the
        # class and the entry.
        {:mechanism_error, ExSandbox.Egress.Allowlist.describe(refusal)}

      # The mechanism's own tag, read before the text.
      shaped ->
        {shaped, flat}

      String.contains?(flat, "template_missing") ->
        {:template_missing, flat}

      String.contains?(flat, "timeout") or String.contains?(flat, "timed out") ->
        {:timeout, flat}

      # A host capability the mechanism cannot use, and a host with no room,
      # are the host's: `:resource_cap` names a tenant over its own limit, and
      # the repair passes start again only a host cause (`sandbox/FR-302`).
      String.contains?(flat, "capability_unavailable") or flat == ":no_capacity" ->
        {:mechanism_error, flat}

      String.contains?(flat, "resource_cap") ->
        {:resource_cap, flat}

      String.contains?(flat, "econnrefused") or String.contains?(flat, "host_unreachable") or
          String.contains?(flat, "nxdomain") ->
        {:host_unreachable, flat}

      true ->
        {:mechanism_error, flat}
    end
  end

  @doc """
  Destroys a record during compensation, treating "already gone" as success.

  The blunt version of this — `{:error, _} -> :ok` — swallows every error,
  including the ones that mean the resource is *still there*: a foreign key
  from `hosting_credentials` blocking the registry row's delete would report
  `:ok` and leave behind exactly the orphan compensation exists to prevent.

  So the two cases are separated. Not-found is success; anything else is
  reported, and Reactor collects it into the run's errors where it is visible.
  """
  @spec undo_destroy(struct()) :: :ok | {:error, term()}
  def undo_destroy(record) do
    case Ash.destroy(record, authorize?: false) do
      :ok ->
        :ok

      {:ok, _} ->
        :ok

      {:error, error} ->
        if already_gone?(error) do
          :ok
        else
          {:error, error}
        end
    end
  end

  @doc """
  Persists the credential `DataStore.create/2` issued for a sandbox.

  Upserted on `role_name`: a second provision, a retried one and a repair
  all reach here with a role that already has a row, and the secret is
  refreshed because `DataStore.create/2` has just reset the role's password.
  """
  @spec issue_credential(String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def issue_credential(sandbox_id, store) do
    Ash.create(
      Lagrange.Hosting.SandboxCredential,
      %{
        sandbox_id: sandbox_id,
        role_name: store.role,
        secret: store.secret,
        data_store_ref: store.data_store_ref
      },
      action: :issue,
      upsert?: true,
      upsert_identity: :unique_role_name,
      upsert_fields: [:secret, :data_store_ref, :sandbox_id],
      authorize?: false
    )
  end

  @doc """
  Runs the saga's data-store and credential steps again for an existing
  sandbox. Both adopt what already exists.
  """
  @spec reissue(struct()) :: {:ok, struct()} | {:error, term()}
  def reissue(%{id: id} = record) do
    attribution = %{
      owner_ref: Map.get(record, :owner_ref),
      project_ref: nil,
      environment_ref: Map.get(record, :environment_ref)
    }

    with {:ok, store} <- Lagrange.Hosting.DataStore.create(id, attribution) do
      issue_credential(id, store)
    end
  end

  @doc """
  The attribution chain for a data-store audit record.

  Read off the environment rather than resolved through the registry, because
  the audit write happens on paths where the registry row does not exist yet
  (creation) or does not (rollback).
  """
  @spec attribution(map()) :: map()
  def attribution(environment) do
    %{
      owner_ref: Map.get(environment, :owner_ref),
      project_ref: environment |> Map.get(:project_id) |> maybe_to_string(),
      environment_ref: environment |> Map.get(:id) |> maybe_to_string()
    }
  end

  defp maybe_to_string(nil), do: nil
  defp maybe_to_string(value), do: to_string(value)

  # `StaleRecord` arrives by design: `hosting_credentials` cascades on its sandbox's
  # delete, so a compensation that finds the credential gone has succeeded.
  @doc false
  @spec already_gone?(term()) :: boolean()
  def already_gone?(%Ash.Error.Query.NotFound{}), do: true
  def already_gone?(%Ash.Error.Changes.StaleRecord{}), do: true

  def already_gone?(%error_class{errors: errors} = error)
      when error_class in @ash_error_classes and is_list(errors) do
    Enum.any?(errors, &already_gone?/1) or gone_by_text?(error)
  end

  def already_gone?(error), do: gone_by_text?(error)

  defp gone_by_text?(error) do
    flat = inspect(error, limit: :infinity)
    String.contains?(flat, "NotFound") or String.contains?(flat, "StaleRecord")
  end

  # The mechanism's failure tags and the cause each one names.
  @tagged_causes %{
    template_missing: :template_missing,
    timeout: :timeout,
    capability_unavailable: :mechanism_error,
    resource_cap: :resource_cap,
    econnrefused: :host_unreachable,
    host_unreachable: :host_unreachable,
    nxdomain: :host_unreachable
  }

  defp shaped_cause(tag) when is_map_key(@tagged_causes, tag), do: @tagged_causes[tag]

  defp shaped_cause({tag, _detail}) when is_map_key(@tagged_causes, tag),
    do: @tagged_causes[tag]

  defp shaped_cause({:error, reason}), do: shaped_cause(reason)

  defp shaped_cause(%DBConnection.ConnectionError{reason: :queue_timeout}), do: :timeout
  defp shaped_cause(%Postgrex.Error{postgres: %{code: :query_canceled}}), do: :timeout

  defp shaped_cause(%error_class{errors: [error]}) when error_class in @ash_error_classes,
    do: shaped_cause(error)

  defp shaped_cause(_reason), do: nil

  defp to_ref(nil), do: nil
  defp to_ref(value), do: to_string(value)

  defmodule Saga do
    @moduledoc """
    The saga proper.

    The registry row comes first: a crash between any two later steps leaves a row
    reconciliation can find, never an unattributable sandbox.
    """
    use Reactor

    alias Lagrange.Hosting.DataStore

    input(:environment)
    input(:sandbox_id)
    input(:actor)

    # Step 1 -- the registry row, first: the upsert makes a concurrent second
    # provision return this row before either caller spends resources.
    step :record do
      argument(:environment, input(:environment))
      argument(:sandbox_id, input(:sandbox_id))

      run(fn %{environment: environment, sandbox_id: sandbox_id}, _ctx ->
        limits = Lagrange.Hosting.Provision.limits(environment)

        Ash.create(
          Lagrange.Hosting.SandboxRecord,
          %{
            id: sandbox_id,
            owner_ref: Map.fetch!(environment, :owner_ref),
            template_ref: Lagrange.Hosting.Provision.template_ref(environment),
            environment_ref: to_string(Map.fetch!(environment, :id)),
            cpu_limit: limits.cpu_limit,
            memory_limit_mb: limits.memory_limit_mb,
            disk_quota_mb: limits.disk_quota_mb,
            service_port: Lagrange.Hosting.Provision.service_port(environment),
            workspace_path: Lagrange.Hosting.Provision.workspace_path(environment),
            mechanism: Map.fetch!(environment, :target_stack),
            # Measured on the host doing the provisioning, not where the row is read.
            enforcement_tier: ExSandbox.Hardening.tier()
          },
          action: :provision,
          authorize?: false
        )
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)

      undo(fn record, %{sandbox_id: own}, _ctx ->
        # `authorize?: false`: compensation runs with whatever actor happened to
        # be in scope, and a rollback that can be refused is not a rollback.
        if record.id == own, do: Lagrange.Hosting.Provision.undo_destroy(record), else: :ok
      end)
    end

    # Step 2 -- the sandbox's own database and its scoped role.
    step :data_store do
      # ⚠️ `result(:record).id`, not `input(:sandbox_id)`: the upsert may return the
      # first caller's row, and every later step must follow it.
      argument(:sandbox_id, result(:record, [:id]))
      argument(:own_id, input(:sandbox_id))
      argument(:environment, input(:environment))

      run(fn %{sandbox_id: sandbox_id, environment: environment}, _ctx ->
        DataStore.create(sandbox_id, Lagrange.Hosting.Provision.attribution(environment))
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)

      undo(fn _result, %{sandbox_id: sandbox_id, own_id: own, environment: environment}, _ctx ->
        if sandbox_id == own,
          do: DataStore.destroy(sandbox_id, Lagrange.Hosting.Provision.attribution(environment))

        :ok
      end)
    end

    # Step 3 -- persist the credential.
    step :credential do
      argument(:sandbox_id, result(:record, [:id]))
      argument(:own_id, input(:sandbox_id))
      argument(:store, result(:data_store))

      run(fn %{sandbox_id: sandbox_id, store: store}, _ctx ->
        Lagrange.Hosting.Provision.issue_credential(sandbox_id, store)
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)

      undo(fn credential, %{sandbox_id: sandbox_id, own_id: own}, _ctx ->
        if sandbox_id == own, do: Lagrange.Hosting.Provision.undo_destroy(credential), else: :ok
      end)
    end

    # Step 4 -- the mechanism. The first step that leaves something running.
    step :provision_compute do
      argument(:environment, input(:environment))
      argument(:sandbox_id, result(:record, [:id]))
      argument(:store, result(:data_store))
      argument(:workspace_path, result(:record, [:workspace_path]))
      argument(:own_id, input(:sandbox_id))

      run(fn %{environment: env, sandbox_id: id, store: store, workspace_path: path}, _ctx ->
        Lagrange.Hosting.Provision.provision_compute(env, id, store.data_store_ref, path)
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)

      undo(fn %{mechanism: mechanism, sandbox: sandbox}, %{sandbox_id: id, own_id: own}, _ctx ->
        if id == own do
          ExSandbox.destroy(mechanism, sandbox)
          Lagrange.Hosting.Beam.Placements.release(mechanism, id, sandbox.memory_limit_mb)
        end

        :ok
      end)
    end

    # Step 5 -- record what the mechanism assigned; `mechanism_ref` is its own handle.
    step :mark_provisioned do
      argument(:record, result(:record))
      argument(:compute, result(:provision_compute))
      argument(:store, result(:data_store))

      run(fn %{record: record, compute: compute, store: store}, _ctx ->
        Ash.update(
          record,
          %{
            mechanism_ref: compute.sandbox.mechanism_ref,
            data_store_ref: store.data_store_ref,
            data_store_placement: store.placement
          },
          action: :mark_provisioned,
          authorize?: false
        )
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)
    end

    # Step 6 -- the derived platform address.
    #
    # ⚠️ Last, so Caddy never certifies a hostname with nothing behind it; a failure
    # here does not fail the provision, since the registration is reconcilable.
    step :derived_address do
      argument(:environment, input(:environment))

      run(fn %{environment: environment}, _ctx ->
        case Lagrange.Hosting.Routing.Address.allocate(environment) do
          {:ok, hostname} ->
            {:ok, register_derived(environment, hostname)}

          # Nothing registered and nothing released, so a repeat is safe.
          {:already_addressed, _hostname} ->
            {:ok, :skipped}

          # No base domain is the normal state before routing is enabled.
          {:error, :base_domain_not_configured} ->
            {:ok, :skipped}

          {:error, reason} ->
            require Logger
            Logger.warning("006: could not derive an address: #{inspect(reason)}")
            {:ok, :skipped}
        end
      end)

      compensate(fn _reason, _args, _ctx -> :ok end)

      # ⚠️ The registration is destroyed; the **label is not**. The label is the
      # project's, and releasing it would hand the name to the next allocator.
      undo(fn
        %Lagrange.Hosting.Routing.DomainRegistration{} = registration, _args, _ctx ->
          _ = Ash.destroy(registration, authorize?: false)
          :ok

        _skipped, _args, _ctx ->
          :ok
      end)
    end

    return(:mark_provisioned)

    # Reported, not raised: the hostname may belong to a recreated environment.
    defp register_derived(environment, hostname) do
      params = %{
        hostname: hostname,
        kind: :derived,
        environment_id: Map.fetch!(environment, :id),
        tenant_id: Map.fetch!(environment, :owner_ref)
      }

      case Lagrange.Hosting.Routing.attach_domain(params, authorize?: false) do
        {:ok, registration} ->
          registration

        {:error, reason} ->
          require Logger
          Logger.warning("006: could not attach #{hostname}: #{inspect(reason)}")
          :skipped
      end
    end
  end

  defdelegate limits(environment), to: Spec
  defdelegate service_port(environment), to: Spec
  defdelegate template_ref(environment), to: Spec
  defdelegate workspace_path(environment), to: Spec
end
