defmodule Lagrange.Hosting do
  @moduledoc """
  The sandbox lifecycle interface every caller uses.

  Callers use the code interfaces below and never learn which mechanism answered.
  They return `Lagrange.Hosting.SandboxRecord`, the registry row; a mechanism
  receives the narrower `ExSandbox.Sandbox`, built at the call site.

  ⚠️ These resources live in the platform database, not in tenant schemas, so
  tenant isolation for them is enforced by policy, not by placement.
  """
  @moduledoc tier: :public
  use Lagrange.Domain, boundary: [top_level?: true, check: [in: false, out: false]]

  resources do
    resource Lagrange.Hosting.Project do
      define(:create_project, action: :create, args: [:owner_ref, :name])
      define(:get_project, action: :read, get_by: [:id])
      define(:list_projects, action: :read)
      define(:rename_project, action: :rename, args: [:name])
      define(:list_listed_projects, action: :listed)
      define(:list_archived_projects, action: :archived)
      define(:archive_project, action: :archive)
      define(:unarchive_project, action: :unarchive)
      define(:soft_delete_project, action: :soft_delete)
    end

    resource Lagrange.Hosting.Environment do
      define(:create_environment, action: :create)
      define(:get_environment, action: :read, get_by: [:id])
      define(:list_environments, action: :read)
    end

    resource Lagrange.Hosting.SandboxRecord do
      define(:get_sandbox, action: :read, get_by: [:id])
      define(:list_sandboxes, action: :read)
    end

    resource Lagrange.Hosting.Template do
      define(:register_template, action: :register)
      define(:list_templates, action: :read)
    end

    resource Lagrange.Hosting.OperationRecord do
      define(:list_operation_records, action: :read)
      define(:recent_for_sandbox, action: :recent_for_sandbox, args: [:sandbox_ref, :since])
    end

    resource(Lagrange.Hosting.SandboxCredential)
    resource(Lagrange.Hosting.Attachment)

    # No `define` entries: every reader is `Lagrange.Hosting.ReapStorage`.
    resource(Lagrange.Hosting.OrphanedStore)

    # No `define` entries: every caller is `Lagrange.Hosting.StoreSnapshots` or the reaper.
    resource(Lagrange.Hosting.StoreSnapshot)
    resource(Lagrange.Hosting.WriteHold)

    # No `define` entries: the deployment worker writes them and the product reads them.
    resource(Lagrange.Hosting.Artifact)
    resource(Lagrange.Hosting.PendingContraction)

    resource Lagrange.Hosting.Deployment do
      define(:in_flight_deployments, action: :in_flight_for, args: [:environment_refs])

      define(:finished_deployment,
        action: :finished_for,
        args: [:environment_refs, :id],
        get?: true
      )

      define(:last_finished_deployment,
        action: :last_finished_for,
        args: [:environment_ref],
        get?: true,
        not_found_error?: false
      )
    end

    # ⚠️ No interface returns a secret value to a caller holding an actor;
    # `application_secrets_for_install` is `Lagrange.Hosting.ApplicationEnv`'s alone.
    resource Lagrange.Hosting.ApplicationSecret do
      define(:put_application_secret, action: :put, args: [:project_ref, :name, :secret])
      define(:declare_application_secret, action: :declare, args: [:project_ref, :name])
      define(:remove_application_secret, action: :remove)
      define(:list_application_secrets, action: :for_project, args: [:project_ref])
      define(:application_secrets_for_install, action: :for_install, args: [:project_ref])
    end

    resource Lagrange.Hosting.ApplicationSetting do
      define(:declare_application_setting, action: :declare, args: [:project_ref, :name])
      define(:put_application_setting, action: :put)
      define(:list_application_settings, action: :for_project, args: [:project_ref])
    end

    resource Lagrange.Hosting.ApplicationSettingChange

    resource Lagrange.Hosting.Mail.Outcome do
      define(:record_mail_outcome, action: :record)
      define(:list_mail_outcomes, action: :for_project, args: [:project_ref])
    end

    resource Lagrange.Hosting.Installation do
      define(:record_installation, action: :record)
      define(:list_installations, action: :for_project, args: [:project_ref])
      define(:remove_installation, action: :remove)
    end

    resource Lagrange.Hosting.PaymentConnection do
      define(:connect_payment, action: :connect, args: [:project_ref])

      define(:payment_connection,
        action: :for_project,
        args: [:project_ref],
        not_found_error?: false
      )

      define(:record_payment_webhook, action: :record_webhook)
      define(:disconnect_payment, action: :disconnect)
    end

    resource Lagrange.Hosting.NextStepOffer do
      define(:record_next_step_offer, action: :record)
      define(:list_next_step_offers, action: :for_project, args: [:project_ref])
    end

    # `record_host_request` is the platform's alone: its resource refuses every actor.
    resource Lagrange.Hosting.NetworkGrant do
      define(:grant_network, action: :grant)
      define(:revoke_network_grant, action: :revoke)
      define(:list_network_grants, action: :for_project, args: [:project_ref])
    end

    resource Lagrange.Hosting.HostRequest do
      define(:record_host_request, action: :record)
      define(:allow_host_request, action: :allow)
      define(:dismiss_host_request, action: :dismiss)
      define(:open_host_requests, action: :open_for_project, args: [:project_ref])
      define(:list_host_requests, action: :for_project, args: [:project_ref])
    end

    resource Lagrange.Hosting.Beam.Gateway do
      define(:readmit_gateway, action: :readmit)

      define(:set_production_eviction,
        action: :set_production_eviction,
        args: [:evict_production]
      )
    end

    resource(Lagrange.Hosting.Beam.Placement)
    resource(Lagrange.Hosting.Beam.WorkspaceHome)
    resource(Lagrange.Hosting.Beam.GatewaySample)
    resource(Lagrange.Hosting.Beam.SandboxSample)
  end

  # The lifecycle interface: sagas over several resources and a mechanism, each
  # with a raising `!` variant.

  defdelegate provision_sandbox(environment, opts \\ []), to: Lagrange.Hosting.Interface
  defdelegate start_sandbox(sandbox, opts \\ []), to: Lagrange.Hosting.Lifecycle

  defdelegate start_sandbox_recovering(sandbox, opts \\ []),
    to: Lagrange.Hosting.Recompute,
    as: :start_sandbox

  defdelegate stop_sandbox(sandbox, opts \\ []), to: Lagrange.Hosting.Lifecycle
  defdelegate destroy_sandbox(sandbox, opts \\ []), to: Lagrange.Hosting.Destroy
  defdelegate sandbox_for_environment(environment_ref, opts \\ []), to: Lagrange.Hosting.Interface

  defdelegate ensure_sandbox_for_environment(environment, opts \\ []),
    to: Lagrange.Hosting.Interface

  defdelegate repair_sandbox(sandbox_record, opts \\ []), to: Lagrange.Hosting.Interface

  defdelegate execute_in_sandbox(sandbox_record, command, opts \\ []),
    to: Lagrange.Hosting.Interface

  defdelegate reconcile_sandboxes(opts \\ []), to: Lagrange.Hosting.Reconcile

  @doc "Whether a start short of memory may stop idle production sandboxes on `gateway` (`sandbox/FR-329`)."
  defdelegate production_eviction?(gateway), to: Lagrange.Hosting.Beam.Eviction, as: :production?
  defdelegate sandbox_status(sandbox_record, opts \\ []), to: Lagrange.Hosting.Interface
  defdelegate environment_sandbox_state(environment_id), to: Lagrange.Hosting.Interface
  defdelegate environment_sandbox_drift(environment_id), to: Lagrange.Hosting.Interface

  defdelegate warm_preview(environment_id),
    to: Lagrange.Hosting.Workers.ColdStartWorker,
    as: :warm

  defdelegate capacity_view(now \\ DateTime.utc_now()),
    to: Lagrange.Hosting.Beam.Capacity,
    as: :view

  defdelegate capacity_percent(measure), to: Lagrange.Hosting.Beam.Capacity, as: :percent
  defdelegate environment_sandbox_address(environment_id, state), to: Lagrange.Hosting.Interface

  defdelegate environment_sandbox_build_reading(environment_id, state),
    to: Lagrange.Hosting.Interface

  alias Lagrange.Hosting.Attachments

  defdelegate attach(holder_ref, attrs, opts \\ []), to: Attachments
  defdelegate reserve(holder_ref, attrs, opts \\ []), to: Attachments
  defdelegate record_sandbox(holder_ref, attrs, opts \\ []), to: Attachments
  defdelegate record_start(holder_ref, attrs, opts \\ []), to: Attachments
  defdelegate record_restore(holder_ref, restore, opts \\ []), to: Attachments
  defdelegate detach(holder_ref, opts \\ []), to: Attachments
  defdelegate attachment(holder_ref, opts \\ []), to: Attachments
  defdelegate occupant(environment_id, opts \\ []), to: Attachments
  defdelegate backfill_attachments(rows, opts \\ []), to: Attachments, as: :backfill

  def attach!(holder_ref, attrs, opts \\ []),
    do: Attachments.bang!(Attachments.attach(holder_ref, attrs, opts))

  def record_sandbox!(holder_ref, attrs, opts \\ []),
    do: Attachments.bang!(Attachments.record_sandbox(holder_ref, attrs, opts))

  def record_start!(holder_ref, attrs, opts \\ []),
    do: Attachments.bang!(Attachments.record_start(holder_ref, attrs, opts))

  def detach!(holder_ref, opts \\ []),
    do: Attachments.bang!(Attachments.detach(holder_ref, opts))

  @doc "The attachment `holder_ref` made; raises when it made none."
  def attachment!(holder_ref, opts \\ []) do
    case Attachments.attachment(holder_ref, opts) do
      {:ok, nil} ->
        raise Ash.Error.Query.NotFound,
          resource: Lagrange.Hosting.Attachment,
          primary_key: %{holder_ref: holder_ref}

      result ->
        Attachments.bang!(result)
    end
  end

  # The fallback; callers read `default_idle_timeout_seconds/0`. Changing it
  # affects only environments created afterwards: each row stores its own.
  @default_idle_timeout_seconds 900

  @doc """
  The idle timeout given to an `:on_demand` environment that names none.

  Operator-configurable, 900 seconds unconfigured
  (`config :lagrange_hosting, Lagrange.Hosting, default_idle_timeout_seconds: n`).
  """
  @spec default_idle_timeout_seconds() :: pos_integer()
  def default_idle_timeout_seconds do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:default_idle_timeout_seconds, @default_idle_timeout_seconds)
  end

  @doc """
  The PubSub topic one organization's sandbox news broadcasts on: an
  environment's observed state and a deployment's advance. A caller that wants
  it subscribes to this by name.
  """
  @spec topic(String.t()) :: String.t()
  def topic(tenant_id), do: "sandbox:" <> to_string(tenant_id)

  @doc "The PubSub topic one project's host requests broadcast on, under its organization."
  @spec host_requests_topic(String.t(), String.t()) :: String.t()
  def host_requests_topic(tenant_id, project_ref),
    do: "host_requests:#{tenant_id}:#{project_ref}"

  @doc """
  What the scope's organization is shown about `environment_id`'s site; `{:error, :not_found}` for an
  environment it cannot read. Its news arrives on `topic/1` as
  `{:site_status, environment_id}`.
  """
  @spec site_facts(Lagrange.Scope.t(), String.t()) ::
          {:ok, Lagrange.Hosting.SiteFacts.t()} | {:error, :not_found}
  def site_facts(%Lagrange.Scope{} = scope, environment_id) do
    case get_environment(environment_id, actor: Lagrange.Hosting.Actor.build(scope)) do
      {:ok, _environment} -> {:ok, Lagrange.Hosting.SiteFacts.read(environment_id)}
      {:error, _refused} -> {:error, :not_found}
    end
  end

  @doc "The site facts for an environment `Lagrange.Hosting.StatusWatcher.subscribe/2` admitted."
  @spec site_facts(Lagrange.Hosting.StatusWatcher.published()) :: Lagrange.Hosting.SiteFacts.t()
  def site_facts(%{environment_id: environment_id, watcher: watcher}) when is_pid(watcher),
    do: Lagrange.Hosting.SiteFacts.read(environment_id)

  @typedoc "What a mechanism reports a sandbox to be."
  @type sandbox_status :: ExSandbox.Mechanism.status()

  @doc """
  Whether the host's container runtime answers (`platform/FR-133/S1`): the
  mechanism under `config :lagrange_hosting, :container_runtime`, Docker's
  unconfigured.
  """
  @spec container_runtime_available?() :: boolean()
  def container_runtime_available? do
    :lagrange_hosting
    |> Lagrange.Config.get_env(:container_runtime, ExSandbox.Mechanism.Docker)
    |> apply(:runtime_available?, [])
  end

  @doc """
  The sentence for a provisioning failure that is a refused network allowlist,
  naming every refused entry, or `nil` for any other failure
  (`platform/FR-133/S2`).
  """
  @spec allowlist_refusal_message(term()) :: String.t() | nil
  def allowlist_refusal_message(reason) do
    case Lagrange.Hosting.Provision.allowlist_refusal(reason) do
      nil -> nil
      refusal -> ExSandbox.Egress.Allowlist.describe(refusal)
    end
  end

  @doc """
  The stored value a rehearsal export writes over every encrypted credential
  (`platform/FR-133/S5`): a fixed placeholder under the current key, so the
  export decrypts and holds no credential.
  """
  @spec rehearsal_placeholder() :: binary()
  def rehearsal_placeholder do
    {:ok, placeholder} = AshSandbox.EncryptedSecret.dump_to_native("rehearsal-placeholder", [])
    placeholder
  end

  @type site_status :: Lagrange.Hosting.SiteFacts.status()
  @type site :: Lagrange.Hosting.SiteFacts.t()

  @doc "A site's status from its sandbox state, availability mode and records, newest first."
  @spec site_status(atom() | nil, atom(), [map()]) :: site_status()
  defdelegate site_status(sandbox_state, mode, records),
    to: Lagrange.Hosting.SiteFacts,
    as: :status

  @doc "Each gateway's placed sandboxes for the operators."
  @spec gateway_sandboxes(String.t()) :: [map()]
  defdelegate gateway_sandboxes(gateway_id), to: Lagrange.Hosting.SiteFacts, as: :for_gateway

  @doc "Each publish phase's usual duration in milliseconds, in walk order (`sandbox/FR-257`)."
  @spec publish_estimate() :: [{atom(), pos_integer()}]
  def publish_estimate do
    medians = Lagrange.Hosting.Publish.Estimate.medians()
    Enum.map(Lagrange.Hosting.Publish.Estimate.phases(), &{&1, Map.fetch!(medians, &1)})
  end

  @doc """
  The PubSub topic one deployment's advances broadcast on, so a deploy monitor
  hears only its own deployment.
  """
  @spec deployment_topic(String.t(), String.t()) :: String.t()
  def deployment_topic(tenant_id, deployment_id),
    do: topic(tenant_id) <> ":deployment:" <> to_string(deployment_id)

  @doc """
  Tells whoever listens that a deployment moved to `state`: once on the
  tenant's topic, where every open studio's publish control counts in-flight
  deployments by project, and once on the deployment's own topic, where its
  monitor listens. The message is
  `{:deployment_advanced, deployment_id, state, project_id}`, a wake-up to
  re-read the row, never the answer.
  """
  @spec announce_deployment(Lagrange.Scope.t() | String.t(), String.t(), atom(), String.t() | nil) ::
          :ok
  def announce_deployment(%Lagrange.Scope{} = scope, deployment_id, state, project_id),
    do: announce_deployment(Lagrange.Scope.tenant_id(scope), deployment_id, state, project_id)

  def announce_deployment(tenant_id, deployment_id, state, project_id)
      when is_binary(tenant_id) and is_binary(deployment_id) do
    message = {:deployment_advanced, deployment_id, state, project_id}
    :ok = Phoenix.PubSub.broadcast(Lagrange.Platform.Config.pubsub(), topic(tenant_id), message)

    Phoenix.PubSub.broadcast(
      Lagrange.Platform.Config.pubsub(),
      deployment_topic(tenant_id, deployment_id),
      message
    )
  end
end
